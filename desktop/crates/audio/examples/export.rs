//! Writes each sound and song as a 16-bit WAV file. The web version uses these files.
//!
//! Usage: `cargo run --release -p loose-audio --example export -- <folder>`

use loose_audio::{Effect, RATE, Track};
use std::path::Path;

fn write(samples: &[f32], file: &Path) {
    let (rate, size) = (RATE as u32, samples.len() as u32 * 2);
    let mut data = Vec::with_capacity(size as usize + 44);
    data.extend(b"RIFF");
    data.extend((size + 36).to_le_bytes());
    data.extend(b"WAVEfmt ");
    data.extend(16u32.to_le_bytes());
    // The format 1 has whole numbers. The file has one channel.
    data.extend([1u16, 1].iter().flat_map(|x| x.to_le_bytes()));
    data.extend([rate, rate * 2].iter().flat_map(|x| x.to_le_bytes()));
    data.extend([2u16, 16].iter().flat_map(|x| x.to_le_bytes()));
    data.extend(b"data");
    data.extend(size.to_le_bytes());
    data.extend(samples.iter().flat_map(|x| ((x.clamp(-1.0, 1.0) * 32767.0) as i16).to_le_bytes()));
    std::fs::write(file, data).expect("The folder must accept new files.");
}

fn main() {
    let folder = std::env::args().nth(1).expect("Write the folder for the files after the command.");
    let folder = Path::new(&folder);
    std::fs::create_dir_all(folder).expect("The game cannot make this folder.");
    for effect in Effect::ALL {
        write(&effect.render(), &folder.join(format!("{}.wav", effect.file_name())));
    }
    for track in Track::ALL {
        // A song gets 0.25 s of its own end before it and 0.25 s of its own start after it.
        // An encoder adds silence at the ends of a file, and the extra parts keep that silence out of the loop.
        let (song, extra) = (track.render(), RATE as usize / 4);
        let long = [&song[song.len() - extra..], &song, &song[..extra]].concat();
        write(&long, &folder.join(format!("song-{}.wav", track.id())));
        println!("{} {} samples, {:.1} s", track.id(), song.len(), song.len() as f64 / RATE);
    }
}
