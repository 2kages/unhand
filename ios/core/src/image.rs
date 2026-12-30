//! The phone only gives a full-size PNG (5 to 7 MB). It is read row by row and halved, so the picture never lies
//! unpacked in memory: iOS ends a tunnel extension that uses more than 50 MB.

use std::io::Cursor;

use crate::link::Result;

/// Pixels of the phone's screen to one pixel of the picture. Places given to the AI count in the picture's pixels.
pub const SHRINK: usize = 2;

/// The picture as a JPEG, and its size.
pub fn shrink(png: &[u8]) -> Result<(Vec<u8>, u32, u32)> {
    let bad = |e: String| format!("picture: {e}");
    let mut decoder = png::Decoder::new(Cursor::new(png));
    decoder.set_transformations(png::Transformations::normalize_to_color8());
    let mut reader = decoder.read_info().map_err(|e| bad(e.to_string()))?;
    let (width, height) = (reader.info().width as usize / SHRINK, reader.info().height as usize / SHRINK);
    let step = reader.output_color_type().0.samples();
    if width == 0 || height == 0 || step < 3 || reader.info().interlaced {
        return Err(bad("unexpected format".into()));
    }
    let mut out = Vec::with_capacity(width * height * 3);
    let mut sums = vec![0u32; width * 3];
    for _ in 0..height {
        sums.fill(0);
        for _ in 0..SHRINK {
            let row = reader.next_row().map_err(|e| bad(e.to_string()))?.ok_or_else(|| bad("too short".into()))?;
            for (sum, block) in sums.chunks_exact_mut(3).zip(row.data().chunks_exact(step * SHRINK)) {
                for pixel in block.chunks_exact(step) {
                    for (s, p) in sum.iter_mut().zip(pixel) {
                        *s += u32::from(*p);
                    }
                }
            }
        }
        out.extend(sums.iter().map(|s| (s / (SHRINK * SHRINK) as u32) as u8));
    }
    let mut jpeg = Vec::new();
    let size = |n: usize| u16::try_from(n).map_err(|_| bad("too big".into()));
    let mut encoder = jpeg_encoder::Encoder::new(&mut jpeg, 72);
    encoder.set_sampling_factor(jpeg_encoder::SamplingFactor::F_2_2);
    encoder.encode(&out, size(width)?, size(height)?, jpeg_encoder::ColorType::Rgb).map_err(|e| bad(e.to_string()))?;
    Ok((jpeg, width as u32, height as u32))
}

#[cfg(test)]
mod tests {
    #[test]
    fn halves_a_picture() {
        // 8 x 4, left half red, right half blue, with an alpha channel
        let mut png = Vec::new();
        let mut encoder = png::Encoder::new(&mut png, 8, 4);
        encoder.set_color(png::ColorType::Rgba);
        let row: Vec<u8> = (0..8).flat_map(|x| if x < 4 { [255, 0, 0, 255] } else { [0, 0, 255, 255] }).collect();
        encoder.write_header().unwrap().write_image_data(&row.repeat(4)).unwrap();
        let (jpeg, width, height) = super::shrink(&png).unwrap();
        assert_eq!((width, height), (4, 2));
        assert!(jpeg.starts_with(&[0xFF, 0xD8]));
        assert!(super::shrink(&jpeg).is_err());
    }
}
