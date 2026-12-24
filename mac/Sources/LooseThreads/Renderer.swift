import AppKit
import LooseThreadsCore
import MetalKit

struct Uniforms {
    var viewport: Vec = .zero
    var origin: Vec = .zero
    var scale: Float = 1
    var time: Float = 0
    var wrap: Float = 0
    var dark: Float = 0
    var world: Vec = .zero
    var pad: Vec = .zero
    var lights: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>) =
        (.zero, .zero, .zero, .zero, .zero, .zero)
}

/// Draws the cloth, the threads, and the effects with Metal.
final class Renderer: NSObject, MTKViewDelegate {
    private let session: Session
    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private let cloth: MTLRenderPipelineState
    private let lamp: MTLRenderPipelineState
    private let sprites: MTLRenderPipelineState
    private let icons: MTLTexture
    private var buffers: [MTLBuffer?] = [nil, nil, nil]
    private var frame = 0
    private let inFlight = DispatchSemaphore(value: 3)
    private var lastTime = CACurrentMediaTime()
    private var uniforms = Uniforms()
    private var list: [Sprite] = []

    init(view: MTKView, session: Session) throws {
        guard let device = view.device, let queue = device.makeCommandQueue() else {
            throw NSError(domain: "LooseThreads", code: 1, userInfo: [NSLocalizedDescriptionKey: "This Mac has no Metal device."])
        }
        self.session = session
        self.device = device
        self.queue = queue
        let library = try device.makeLibrary(source: shaderSource, options: nil)

        func pipeline(_ vertex: String, _ fragment: String, blend: Bool) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name: vertex)
            d.fragmentFunction = library.makeFunction(name: fragment)
            let c = d.colorAttachments[0]!
            c.pixelFormat = view.colorPixelFormat
            c.isBlendingEnabled = blend
            c.sourceRGBBlendFactor = .one
            c.sourceAlphaBlendFactor = .one
            c.destinationRGBBlendFactor = .oneMinusSourceAlpha
            c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            return try device.makeRenderPipelineState(descriptor: d)
        }
        cloth = try pipeline("fullVertex", "clothFragment", blend: false)
        lamp = try pipeline("fullVertex", "lampFragment", blend: true)
        sprites = try pipeline("spriteVertex", "spriteFragment", blend: true)
        icons = try Self.makeIcons(device, queue)
        super.init()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let dt = Float(min(now - lastTime, 0.1))
        lastTime = now
        MainActor.assumeIsolated { session.advance(dt) }

        // This function runs on the main thread, so it must not wait for a slow GPU. It skips the frame.
        guard inFlight.wait(timeout: .now()) == .success else { return }
        guard let descriptor = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let commands = queue.makeCommandBuffer() else { inFlight.signal(); return }
        commands.addCompletedHandler { [inFlight] _ in inFlight.signal() }
        MainActor.assumeIsolated {
            let backing = view.drawableSize.width / max(view.bounds.width, 1)
            encode(commands, descriptor, size: view.drawableSize, backing: backing, dt)
        }
        commands.present(drawable)
        commands.commit()
    }

    /// Draws one frame into a texture. The snapshot tool uses it. The result is the time that the GPU used, in seconds.
    @discardableResult
    @MainActor func drawFrame(into texture: MTLTexture, backing: CGFloat, dt: Float) -> Double {
        let descriptor = MTLRenderPassDescriptor()
        descriptor.colorAttachments[0].texture = texture
        descriptor.colorAttachments[0].loadAction = .clear
        descriptor.colorAttachments[0].storeAction = .store
        let commands = queue.makeCommandBuffer()!
        encode(commands, descriptor, size: CGSize(width: texture.width, height: texture.height), backing: backing, dt)
        commands.commit()
        commands.waitUntilCompleted()
        return commands.gpuEndTime - commands.gpuStartTime
    }

    @MainActor private func encode(_ commands: MTLCommandBuffer, _ descriptor: MTLRenderPassDescriptor,
                                   size: CGSize, backing: CGFloat, _ dt: Float) {
        prepareUniforms(Vec(Float(size.width), Float(size.height)), Float(backing), dt)
        buildSprites()
        let buffer = upload()

        let encoder = commands.makeRenderCommandEncoder(descriptor: descriptor)!
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.setRenderPipelineState(cloth)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        if !list.isEmpty, let buffer {
            encoder.setRenderPipelineState(sprites)
            encoder.setVertexBuffer(buffer, offset: 0, index: 0)
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
            encoder.setFragmentTexture(icons, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: list.count)
        }
        if uniforms.dark > 0.001 {
            encoder.setRenderPipelineState(lamp)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        encoder.endEncoding()
    }

    @MainActor private func prepareUniforms(_ size: Vec, _ backing: Float, _ dt: Float) {
        let round = session.round
        let points = CGSize(width: CGFloat(size.x / backing), height: CGFloat(size.y / backing))
        let top = Float(Layout.strip(points)) * backing
        let margin: Float = 34 * backing
        let world = round.rules.size
        var scale = min((size.x - margin * 2) / world.x, (size.y - top - margin) / world.y)
        var origin = Vec((size.x - world.x * scale) / 2, top + (size.y - top - margin - world.y * scale) / 2 + 8 * backing)
        if session.phase == .menu {
            // Behind the menu, the cloth fills the window and its hem stays out of view.
            scale = max(size.x / world.x, size.y / world.y) * 1.01
            origin = (size - world * scale) / 2
        }

        let shake = session.effects.trauma * session.effects.trauma * (session.reducesMotion ? 0 : 1)
        let t = Float(CACurrentMediaTime().truncatingRemainder(dividingBy: 1000))
        origin += Vec(sin(t * 71) + sin(t * 113), cos(t * 83) + sin(t * 127)) * shake * 7 * scale

        func ease(_ value: Float, _ goal: Float, _ rate: Float) -> Float { value + (goal - value) * (1 - exp(-rate * dt)) }
        let open = round.needles.contains { $0.alive && $0.has(.wrap) }
        uniforms.viewport = size
        uniforms.origin = origin
        uniforms.scale = scale
        uniforms.time = t
        uniforms.wrap = ease(uniforms.wrap, open ? 1 : 0, 9)
        uniforms.dark = ease(uniforms.dark, round.lampOutRemaining > 0 && !round.finished && session.phase != .menu ? 1 : 0, 5)
        uniforms.world = world
        withUnsafeMutableBytes(of: &uniforms.lights) { raw in
            let lights = raw.bindMemory(to: SIMD4<Float>.self)
            for i in 0 ..< 6 {
                let n = i < round.needles.count ? round.needles[i] : nil
                lights[i] = n.map { SIMD4($0.position.x, $0.position.y, $0.alive ? 1 : 0, 0) } ?? .zero
            }
        }
    }

    // MARK: Sprites

    @MainActor private func buildSprites() {
        let round = session.round
        let effects = session.effects
        list.removeAll(keepingCapacity: true)
        let shadow = SIMD4<Float>(0.016, 0.024, 0.052, 1)

        for tear in effects.tears {
            let grow = min(1, tear.age * 9)
            list.append(Sprite(a: tear.position, b: tear.position, color: [1, 1, 1, 1], radius: tear.radius * grow,
                               kind: Sprite.Kind.tear, p0: tear.seed))
        }

        let open = round.openSegments
        func addShadow(_ s: Segment) {
            let offset = Vec(0.35, 0.55) * s.radius
            list.append(Sprite(a: s.a + offset, b: s.b + offset, color: shadow, radius: s.radius * 1.12, kind: Sprite.Kind.solid))
        }
        func addThread(_ s: Segment, shrink: Float = 1) {
            list.append(Sprite(a: s.a, b: s.b, color: SIMD4(Dye.all[session.dye(of: s.owner)].rgb, 1),
                               radius: s.radius * shrink, kind: Sprite.Kind.thread, p0: s.arcStart))
        }
        round.segments.forEach(addShadow)
        open.forEach(addShadow)
        round.segments.forEach { addThread($0) }
        open.forEach { addThread($0) }

        for group in effects.loose {
            let k = 1 - group.age / 0.7
            for s in group.segments {
                var moved = s
                let lift = Vec(sin(s.arcStart * 0.05 + group.age * 14) * 7, -20 * group.age) * (1 - k)
                moved.a += lift
                moved.b += lift
                addThread(moved, shrink: k)
            }
        }

        for button in round.buttons {
            // The button lands with one small bounce.
            let t = min(button.age / 0.38, 1)
            let pop = 1 + 1.9 * powf(t - 1, 3) + 0.9 * powf(t - 1, 2)
            let sway = sin(button.age * 2.4 + button.position.x) * 0.02
            list.append(Sprite(a: button.position, b: button.position, color: SIMD4(button.notion.audience.rgb, 1),
                               radius: Round.buttonRadius * max(0.05, pop + sway), kind: Sprite.Kind.button,
                               p0: Float(button.notion.rawValue), p1: Float(button.notion.audience.rawValue)))
        }

        for (i, n) in round.needles.enumerated() where n.alive {
            let color = Dye.all[session.dye(of: i)].rgb
            let r = max(round.radius(of: n), 3)
            let ahead = heading(n.angle)
            let eye = n.position - ahead * (17 + r * 2.6)
            let tip = n.position + ahead * r * 0.8
            list.append(Sprite(a: n.position, b: n.position, color: SIMD4(color, 0.34), radius: 26 + r * 2, kind: Sprite.Kind.glow))
            if n.has(.thimble) {
                list.append(Sprite(a: n.position, b: n.position, color: SIMD4(Audience.me.rgb, 0.9), radius: 17 + r,
                                   kind: Sprite.Kind.ring, p0: 1.4))
            }
            list.append(Sprite(a: eye + Vec(3, 5), b: tip + Vec(3, 5), color: [0, 0, 0, 0.42], radius: r * 0.7, kind: Sprite.Kind.solid))
            list.append(Sprite(a: eye, b: tip, color: SIMD4(color, 1), radius: r * 0.95, kind: Sprite.Kind.needle))
            if session.showsAim {
                for dot in 1 ... 5 {
                    let p = tip + ahead * Float(dot) * 17
                    list.append(Sprite(a: p, b: p + ahead * 7, color: SIMD4(color, 1 - Float(dot) * 0.16), radius: 1.7, kind: Sprite.Kind.solid))
                }
            }
        }

        for ring in effects.rings {
            let t = ring.age / ring.life
            let radius = ring.reach * (1 - powf(1 - t, 3))
            list.append(Sprite(a: ring.position, b: ring.position, color: SIMD4(ring.color, 1 - t), radius: radius,
                               kind: Sprite.Kind.ring, p0: 4 * (1 - t) + 0.4))
        }
        for l in effects.lint {
            let half = heading(l.angle) * l.length / 2
            list.append(Sprite(a: l.position - half, b: l.position + half, color: SIMD4(l.color, 1 - powf(l.age / l.life, 3)),
                               radius: l.radius, kind: Sprite.Kind.solid))
        }
    }

    private func upload() -> MTLBuffer? {
        frame = (frame + 1) % 3
        let bytes = list.count * MemoryLayout<Sprite>.stride
        guard bytes > 0 else { return nil }
        if buffers[frame] == nil || buffers[frame]!.length < bytes {
            buffers[frame] = device.makeBuffer(length: max(bytes * 2, 1 << 18), options: .storageModeShared)
        }
        list.withUnsafeBytes { buffers[frame]!.contents().copyMemory(from: $0.baseAddress!, byteCount: bytes) }
        return buffers[frame]
    }

    // MARK: Icons

    /// Draws the 16 button icons into one texture with four columns and four rows.
    private static func makeIcons(_ device: MTLDevice, _ queue: MTLCommandQueue) throws -> MTLTexture {
        let cell = 256
        let side = cell * 4
        let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        for notion in Notion.allCases {
            let config = NSImage.SymbolConfiguration(pointSize: 120, weight: .bold)
            guard let image = NSImage(systemSymbolName: notion.symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(config) else {
                assertionFailure("missing symbol \(notion.symbol)")
                continue
            }
            let fit = CGFloat(cell) * 0.86 / max(image.size.width, image.size.height)
            let size = CGSize(width: image.size.width * fit, height: image.size.height * fit)
            let column = notion.rawValue % 4, row = notion.rawValue / 4
            let center = CGPoint(x: (CGFloat(column) + 0.5) * CGFloat(cell), y: CGFloat(side) - (CGFloat(row) + 0.5) * CGFloat(cell))
            image.draw(in: CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height))
        }
        NSGraphicsContext.restoreGraphicsState()

        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: side, height: side, mipmapped: true)
        d.usage = .shaderRead
        let texture = device.makeTexture(descriptor: d)!
        texture.replace(region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0, withBytes: context.data!, bytesPerRow: side * 4)
        let commands = queue.makeCommandBuffer()!
        let blit = commands.makeBlitCommandEncoder()!
        blit.generateMipmaps(for: texture)
        blit.endEncoding()
        commands.commit()
        return texture
    }
}
