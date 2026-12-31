use tract_onnx::prelude::*;

use crate::model::Network;
use crate::{Face, FaceError, Result, RgbImage};

const INPUT: usize = 80;
const CROP_SCALE: f32 = 2.7;
const REAL_CLASS: usize = 1;

pub struct LivenessModel {
    network: Network,
}

impl LivenessModel {
    pub fn load(model: &[u8]) -> Result<Self> {
        Ok(Self {
            network: Network::load(model, INPUT, INPUT)?,
        })
    }

    pub fn real_probability(&self, image: &RgbImage, face: &Face) -> Result<f32> {
        let [left, top, width, height] = crop_region(image, face);
        let plane = INPUT * INPUT;
        let mut input = vec![0f32; 3 * plane];
        for y in 0..INPUT {
            for x in 0..INPUT {
                let sx = left + (x as f32 + 0.5) * width / INPUT as f32 - 0.5;
                let sy = top + (y as f32 + 0.5) * height / INPUT as f32 - 0.5;
                let rgb = image.sample(sx.max(0.0), sy.max(0.0));
                for channel in 0..3 {
                    input[channel * plane + y * INPUT + x] = rgb[2 - channel];
                }
            }
        }
        let output = self
            .network
            .run(Tensor::from_shape(&[1, 3, INPUT, INPUT], &input)?)?;
        let view = output[0].view();
        let logits = view.as_slice::<f32>()?;
        if logits.len() != 3 {
            return Err(FaceError::Model("unexpected liveness output".into()));
        }
        let max = logits.iter().copied().fold(f32::MIN, f32::max);
        let exp: Vec<f32> = logits.iter().map(|v| (v - max).exp()).collect();
        Ok(exp[REAL_CLASS] / exp.iter().sum::<f32>())
    }
}

fn crop_region(image: &RgbImage, face: &Face) -> [f32; 4] {
    let (image_width, image_height) = (image.width() as f32, image.height() as f32);
    let (face_width, face_height) = (face.width.max(1.0), face.height.max(1.0));
    let scale = CROP_SCALE
        .min((image_height - 1.0) / face_height)
        .min((image_width - 1.0) / face_width);
    let (width, height) = (face_width * scale, face_height * scale);
    let left = (face.x + face_width / 2.0 - width / 2.0).clamp(0.0, image_width - width);
    let top = (face.y + face_height / 2.0 - height / 2.0).clamp(0.0, image_height - height);
    [left, top, width, height]
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn crop_stays_inside_image() {
        let image = RgbImage::new(100, 80, vec![0; 100 * 80 * 3]).unwrap();
        for (x, y, size) in [(0.0, 0.0, 20.0), (85.0, 70.0, 30.0), (10.0, 5.0, 79.0)] {
            let face = Face {
                x,
                y,
                width: size,
                height: size,
                score: 1.0,
                landmarks: [[0.0; 2]; 5],
            };
            let [l, t, w, h] = crop_region(&image, &face);
            assert!(l >= 0.0 && t >= 0.0 && l + w <= 100.0 && t + h <= 80.0);
        }
    }
}
