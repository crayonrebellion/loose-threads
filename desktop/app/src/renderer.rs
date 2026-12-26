//! Draws the cloth, the threads, and the effects.

use crate::art;
use crate::effects::Loose;
use crate::look::{self, DYES, Rgb, audience_rgb};
use crate::session::{Phase, Session};
use bytemuck::{Pod, Zeroable, bytes_of, cast_slice};
use loose_rules::{Audience, EffectKind, Round, Segment, Vec2, heading};
use std::time::Instant;
use wgpu::*;

#[repr(C)]
#[derive(Clone, Copy, Default, Pod, Zeroable)]
struct Uniforms {
    viewport: Vec2,
    origin: Vec2,
    scale: f32,
    time: f32,
    wrap: f32,
    dark: f32,
    world: Vec2,
    pad: Vec2,
    lights: [[f32; 4]; 6],
}

/// One shape in the sprite buffer. The layout must match `Sprite` in the shader.
#[repr(C)]
#[derive(Clone, Copy, Pod, Zeroable)]
struct Sprite {
    a: Vec2,
    b: Vec2,
    color: [f32; 4],
    radius: f32,
    kind: f32,
    p0: f32,
    p1: f32,
}

const THREAD: f32 = 0.0;
const SOLID: f32 = 1.0;
const BUTTON: f32 = 2.0;
const NEEDLE: f32 = 3.0;
const RING: f32 = 5.0;
const TEAR: f32 = 6.0;
const GLOW: f32 = 7.0;

fn sprite(kind: f32, a: Vec2, b: Vec2, [red, green, blue]: Rgb, opacity: f32, radius: f32) -> Sprite {
    Sprite { a, b, color: [red, green, blue, opacity], radius, kind, p0: 0.0, p1: 0.0 }
}

pub struct Renderer {
    cloth: RenderPipeline,
    lamp: RenderPipeline,
    sprites: RenderPipeline,
    group: BindGroup,
    uniform_buffer: Buffer,
    sprite_buffer: Buffer,
    uniforms: Uniforms,
    list: Vec<Sprite>,
    start: Instant,
    /// The computer asks the program to show less motion, so the camera does not shake.
    pub reduces_motion: bool,
}

fn sprite_buffer(device: &Device, size: u64) -> Buffer {
    device.create_buffer(&BufferDescriptor { label: Some("sprites"), size, usage: BufferUsages::VERTEX | BufferUsages::COPY_DST, mapped_at_creation: false })
}

impl Renderer {
    pub fn new(device: &Device, queue: &Queue, format: TextureFormat) -> Self {
        let module = device.create_shader_module(include_wgsl!("cloth.wgsl"));
        let entry = |binding, visibility, ty| BindGroupLayoutEntry { binding, visibility, ty, count: None };
        let layout = device.create_bind_group_layout(&BindGroupLayoutDescriptor {
            label: None,
            entries: &[
                entry(0, ShaderStages::VERTEX_FRAGMENT, BindingType::Buffer { ty: BufferBindingType::Uniform, has_dynamic_offset: false, min_binding_size: None }),
                entry(1, ShaderStages::FRAGMENT, BindingType::Texture { sample_type: TextureSampleType::Float { filterable: true }, view_dimension: TextureViewDimension::D2, multisampled: false }),
                entry(2, ShaderStages::FRAGMENT, BindingType::Sampler(SamplerBindingType::Filtering)),
            ],
        });
        let pipes = device.create_pipeline_layout(&PipelineLayoutDescriptor { label: None, bind_group_layouts: &[Some(&layout)], immediate_size: 0 });
        let pipeline = |vertex: &str, fragment: &str, buffers: &[Option<VertexBufferLayout>], topology, blend| {
            device.create_render_pipeline(&RenderPipelineDescriptor {
                label: Some(fragment),
                layout: Some(&pipes),
                vertex: VertexState { module: &module, entry_point: Some(vertex), compilation_options: Default::default(), buffers },
                primitive: PrimitiveState { topology, ..Default::default() },
                depth_stencil: None,
                multisample: Default::default(),
                fragment: Some(FragmentState {
                    module: &module,
                    entry_point: Some(fragment),
                    compilation_options: Default::default(),
                    targets: &[Some(ColorTargetState { format, blend, write_mask: ColorWrites::ALL })],
                }),
                multiview_mask: None,
                cache: None,
            })
        };
        let attributes = vertex_attr_array![0 => Float32x2, 1 => Float32x2, 2 => Float32x4, 3 => Float32, 4 => Float32, 5 => Float32, 6 => Float32];
        let sprites = Some(VertexBufferLayout { array_stride: size_of::<Sprite>() as u64, step_mode: VertexStepMode::Instance, attributes: &attributes });
        let (triangles, blend) = (PrimitiveTopology::TriangleList, Some(BlendState::PREMULTIPLIED_ALPHA_BLENDING));

        let uniform_buffer = device.create_buffer(&BufferDescriptor { label: Some("uniforms"), size: size_of::<Uniforms>() as u64, usage: BufferUsages::UNIFORM | BufferUsages::COPY_DST, mapped_at_creation: false });
        let smooth = SamplerDescriptor { mag_filter: FilterMode::Linear, min_filter: FilterMode::Linear, mipmap_filter: MipmapFilterMode::Linear, ..Default::default() };
        let group = device.create_bind_group(&BindGroupDescriptor {
            label: None,
            layout: &layout,
            entries: &[
                BindGroupEntry { binding: 0, resource: uniform_buffer.as_entire_binding() },
                BindGroupEntry { binding: 1, resource: BindingResource::TextureView(&icons(device, queue)) },
                BindGroupEntry { binding: 2, resource: BindingResource::Sampler(&device.create_sampler(&smooth)) },
            ],
        });
        Self {
            cloth: pipeline("full_vertex", "cloth_fragment", &[], triangles, None),
            lamp: pipeline("full_vertex", "lamp_fragment", &[], triangles, blend),
            sprites: pipeline("sprite_vertex", "sprite_fragment", &[sprites], PrimitiveTopology::TriangleStrip, blend),
            group,
            uniform_buffer,
            sprite_buffer: sprite_buffer(device, 1 << 18),
            uniforms: Uniforms::default(),
            list: vec![],
            start: Instant::now(),
            reduces_motion: false,
        }
    }

    /// Sends the present state of the game to the graphics device. `points` is the number of pixels in one point.
    pub fn prepare(&mut self, device: &Device, queue: &Queue, session: &Session, size: Vec2, points: f32, dt: f32) {
        self.prepare_uniforms(session, size, points, dt);
        self.build_sprites(session);
        let data: &[u8] = cast_slice(&self.list);
        if data.len() as u64 > self.sprite_buffer.size() {
            self.sprite_buffer = sprite_buffer(device, (data.len() as u64 * 2).next_multiple_of(4));
        }
        queue.write_buffer(&self.sprite_buffer, 0, data);
        queue.write_buffer(&self.uniform_buffer, 0, bytes_of(&self.uniforms));
    }

    pub fn draw(&self, pass: &mut RenderPass) {
        pass.set_bind_group(0, &self.group, &[]);
        pass.set_pipeline(&self.cloth);
        pass.draw(0..3, 0..1);
        pass.set_pipeline(&self.sprites);
        pass.set_vertex_buffer(0, self.sprite_buffer.slice(..));
        pass.draw(0..4, 0..self.list.len() as u32);
        if self.uniforms.dark > 0.001 {
            pass.set_pipeline(&self.lamp);
            pass.draw(0..3, 0..1);
        }
    }

    fn prepare_uniforms(&mut self, session: &Session, size: Vec2, points: f32, dt: f32) {
        let round = &session.round;
        let world = round.rules.size;
        let (top, margin) = (look::strip(size / points) * points, 34.0 * points);
        let mut scale = ((size.x - margin * 2.0) / world.x).min((size.y - top - margin) / world.y);
        let mut origin = Vec2::new((size.x - world.x * scale) / 2.0, top + (size.y - top - margin - world.y * scale) / 2.0 + 8.0 * points);
        if session.phase == Phase::Menu {
            // Behind the menu, the cloth fills the window and its hem stays out of view.
            scale = (size.x / world.x).max(size.y / world.y) * 1.01;
            origin = (size - world * scale) / 2.0;
        }
        let t = self.start.elapsed().as_secs_f32() % 1000.0;
        if !self.reduces_motion {
            let shake = session.effects.trauma * session.effects.trauma * 7.0 * scale;
            origin += Vec2::new((t * 71.0).sin() + (t * 113.0).sin(), (t * 83.0).cos() + (t * 127.0).sin()) * shake;
        }

        let ease = |value: f32, is_on: bool, rate: f32| value + (is_on as u8 as f32 - value) * (1.0 - (-rate * dt).exp());
        let u = &mut self.uniforms;
        (u.viewport, u.origin, u.scale, u.time, u.world) = (size, origin, scale, t, world);
        u.wrap = ease(u.wrap, session.has_open_hem(), 9.0);
        u.dark = ease(u.dark, session.is_dark(), 5.0);
        u.lights = std::array::from_fn(|i| round.needles.get(i).filter(|n| n.alive).map_or([0.0; 4], |n| [n.position.x, n.position.y, 1.0, 0.0]));
    }

    fn build_sprites(&mut self, session: &Session) {
        let (round, effects, list) = (&session.round, &session.effects, &mut self.list);
        list.clear();
        for tear in &effects.tears {
            let radius = tear.radius * (tear.age * 9.0).min(1.0);
            list.push(Sprite { p0: tear.seed, ..sprite(TEAR, tear.position, tear.position, [1.0; 3], 1.0, radius) });
        }

        let colors: Vec<Rgb> = (0..round.needles.len()).map(|i| DYES[session.seat_of(i)].rgb).collect();
        let shadow = |s: &Segment| {
            let offset = Vec2::new(0.35, 0.55) * s.radius;
            sprite(SOLID, s.a + offset, s.b + offset, [0.016, 0.024, 0.052], 1.0, s.radius * 1.12)
        };
        let thread = |s: &Segment, lift: Vec2, size: f32| Sprite { p0: s.arc_start, ..sprite(THREAD, s.a + lift, s.b + lift, colors[s.owner], 1.0, s.radius * size) };
        let threads = || round.segments.iter().chain(round.open_segments());
        list.extend(threads().map(shadow));
        list.extend(threads().map(|s| thread(s, Vec2::ZERO, 1.0)));
        for group in &effects.loose {
            let k = 1.0 - group.age / Loose::LIFE;
            list.extend(group.segments.iter().map(|s| {
                let lift = Vec2::new((s.arc_start * 0.05 + group.age * 14.0).sin() * 7.0, -20.0 * group.age) * (1.0 - k);
                thread(s, lift, k)
            }));
        }

        for button in &round.buttons {
            // The button lands with one small bounce.
            let t = (button.age / 0.38).min(1.0) - 1.0;
            let pop = 1.0 + 1.9 * t * t * t + 0.9 * t * t;
            let sway = (button.age * 2.4 + button.position.x).sin() * 0.02;
            let (audience, p) = (button.notion.audience(), button.position);
            let shape = sprite(BUTTON, p, p, audience_rgb(audience), 1.0, Round::BUTTON_RADIUS * (pop + sway).max(0.05));
            list.push(Sprite { p0: button.notion as u8 as f32, p1: audience as u8 as f32, ..shape });
        }

        for (n, color) in round.needles.iter().zip(&colors).filter(|(n, _)| n.alive) {
            let (p, r, ahead) = (n.position, round.radius(n).max(3.0), heading(n.angle));
            let (eye, tip) = (p - ahead * (17.0 + r * 2.6), p + ahead * r * 0.8);
            list.push(sprite(GLOW, p, p, *color, 0.34, 26.0 + r * 2.0));
            if n.has(EffectKind::Thimble) {
                list.push(Sprite { p0: 1.4, ..sprite(RING, p, p, audience_rgb(Audience::Me), 0.9, 17.0 + r) });
            }
            let below = Vec2::new(3.0, 5.0);
            list.push(sprite(SOLID, eye + below, tip + below, look::BLACK, 0.42, r * 0.7));
            list.push(sprite(NEEDLE, eye, tip, *color, 1.0, r * 0.95));
            if session.phase == Phase::Ready {
                // A line of dots shows the direction before the start.
                list.extend((1..=5).map(|dot| {
                    let start = tip + ahead * dot as f32 * 17.0;
                    sprite(SOLID, start, start + ahead * 7.0, *color, 1.0 - dot as f32 * 0.16, 1.7)
                }));
            }
        }

        for ring in &effects.rings {
            let left = 1.0 - ring.age / ring.life;
            let shape = sprite(RING, ring.position, ring.position, ring.color, left, ring.reach * (1.0 - left.powi(3)));
            list.push(Sprite { p0: 4.0 * left + 0.4, ..shape });
        }
        for l in &effects.lint {
            let half = heading(l.angle) * l.length / 2.0;
            list.push(sprite(SOLID, l.position - half, l.position + half, l.color, 1.0 - (l.age / l.life).powi(3), l.radius));
        }
    }
}

/// Makes the texture with the 16 icons. Each smaller level has the average of four pixels.
fn icons(device: &Device, queue: &Queue) -> TextureView {
    let mut side = art::ICON_SIDE * 4;
    let levels = side.ilog2() - 1;
    let texture = device.create_texture(&TextureDescriptor {
        label: Some("icons"),
        size: Extent3d { width: side, height: side, depth_or_array_layers: 1 },
        mip_level_count: levels,
        sample_count: 1,
        dimension: TextureDimension::D2,
        format: TextureFormat::R8Unorm,
        usage: TextureUsages::TEXTURE_BINDING | TextureUsages::COPY_DST,
        view_formats: &[],
    });
    let mut data = art::icon_sheet();
    for level in 0..levels {
        queue.write_texture(
            TexelCopyTextureInfo { mip_level: level, ..texture.as_image_copy() },
            &data,
            TexelCopyBufferLayout { offset: 0, bytes_per_row: Some(side), rows_per_image: None },
            Extent3d { width: side, height: side, depth_or_array_layers: 1 },
        );
        let (old, half) = (side as usize, side as usize / 2);
        data = (0..half * half)
            .map(|i| {
                let corner = i / half * 2 * old + i % half * 2;
                let sum: u16 = [corner, corner + 1, corner + old, corner + old + 1].iter().map(|n| data[*n] as u16).sum();
                (sum / 4) as u8
            })
            .collect();
        side /= 2;
    }
    texture.create_view(&Default::default())
}
