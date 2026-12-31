use tract_onnx::prelude::*;

use crate::model::Network;
use crate::{FaceError, Result, RgbImage};

const INPUT: usize = 320;
const STRIDES: [usize; 3] = [8, 16, 32];
const NMS_IOU: f32 = 0.3;

#[derive(Debug, Clone, PartialEq)]
pub struct Face {
    pub x: f32,
    pub y: f32,
    pub width: f32,
    pub height: f32,
    pub score: f32,
    pub landmarks: [[f32; 2]; 5],
}

impl Face {
    pub fn area(&self) -> f32 {
        self.width.max(0.0) * self.height.max(0.0)
    }

    fn iou(&self, other: &Self) -> f32 {
        let left = self.x.max(other.x);
        let top = self.y.max(other.y);
        let right = (self.x + self.width).min(other.x + other.width);
        let bottom = (self.y + self.height).min(other.y + other.height);
        let overlap = (right - left).max(0.0) * (bottom - top).max(0.0);
        overlap / (self.area() + other.area() - overlap).max(f32::EPSILON)
    }
}

pub struct Detector {
    network: Network,
    min_score: f32,
}

impl Detector {
    pub fn load(model: &[u8], min_score: f32) -> Result<Self> {
        Ok(Self {
            network: Network::load(model, INPUT, INPUT)?,
            min_score,
        })
    }

    pub fn detect(&self, image: &RgbImage) -> Result<Vec<Face>> {
        let scale = INPUT as f32 / image.width().max(image.height()) as f32;
        let inverse = 1.0 / scale;
        let used_width = ((image.width() as f32 * scale).round() as usize).clamp(1, INPUT);
        let used_height = ((image.height() as f32 * scale).round() as usize).clamp(1, INPUT);
        let taps = (inverse.ceil() as usize).clamp(1, 4);

        let mut input = vec![0f32; 3 * INPUT * INPUT];
        for y in 0..used_height {
            for x in 0..used_width {
                let mut sum = [0f32; 3];
                for ty in 0..taps {
                    for tx in 0..taps {
                        let sx = (x as f32 + (tx as f32 + 0.5) / taps as f32) * inverse;
                        let sy = (y as f32 + (ty as f32 + 0.5) / taps as f32) * inverse;
                        let px = (sx as usize).min(image.width() - 1);
                        let py = (sy as usize).min(image.height() - 1);
                        let i = (py * image.width() + px) * 3;
                        for (channel, value) in sum.iter_mut().enumerate() {
                            *value += f32::from(image.data()[i + channel]);
                        }
                    }
                }
                let count = (taps * taps) as f32;
                for (plane, channel) in [2usize, 1, 0].into_iter().enumerate() {
                    input[plane * INPUT * INPUT + y * INPUT + x] = sum[channel] / count;
                }
            }
        }

        let outputs = self
            .network
            .run(Tensor::from_shape(&[1, 3, INPUT, INPUT], &input)?)?;
        if outputs.len() != 12 {
            return Err(FaceError::Model(format!(
                "detector returned {} outputs",
                outputs.len()
            )));
        }

        let mut faces = Vec::new();
        for (level, stride) in STRIDES.into_iter().enumerate() {
            let class = outputs[level].view();
            let object = outputs[level + 3].view();
            let boxes = outputs[level + 6].view();
            let points = outputs[level + 9].view();
            let class = class.as_slice::<f32>()?;
            let object = object.as_slice::<f32>()?;
            let boxes = boxes.as_slice::<f32>()?;
            let points = points.as_slice::<f32>()?;
            let columns = INPUT / stride;
            let step = stride as f32;
            for index in 0..columns * columns {
                let score = (class[index].clamp(0.0, 1.0) * object[index].clamp(0.0, 1.0)).sqrt();
                if score < self.min_score {
                    continue;
                }
                let column = (index % columns) as f32;
                let row = (index / columns) as f32;
                let b = &boxes[index * 4..index * 4 + 4];
                let p = &points[index * 10..index * 10 + 10];
                let width = b[2].exp() * step;
                let height = b[3].exp() * step;
                let mut landmarks = [[0f32; 2]; 5];
                for (n, landmark) in landmarks.iter_mut().enumerate() {
                    *landmark = [
                        (p[n * 2] + column) * step * inverse,
                        (p[n * 2 + 1] + row) * step * inverse,
                    ];
                }
                faces.push(Face {
                    x: ((column + b[0]) * step - width / 2.0) * inverse,
                    y: ((row + b[1]) * step - height / 2.0) * inverse,
                    width: width * inverse,
                    height: height * inverse,
                    score,
                    landmarks,
                });
            }
        }
        Ok(suppress(faces))
    }
}

fn suppress(mut faces: Vec<Face>) -> Vec<Face> {
    faces.sort_by(|a, b| b.score.total_cmp(&a.score));
    let mut kept: Vec<Face> = Vec::new();
    for face in faces {
        if kept.iter().all(|k| k.iou(&face) < NMS_IOU) {
            kept.push(face);
        }
    }
    kept
}

#[cfg(test)]
mod tests {
    use super::*;

    fn face(x: f32, score: f32) -> Face {
        Face {
            x,
            y: 0.0,
            width: 10.0,
            height: 10.0,
            score,
            landmarks: [[0.0; 2]; 5],
        }
    }

    #[test]
    fn suppression_keeps_best_of_each_cluster() {
        let kept = suppress(vec![face(0.0, 0.7), face(1.0, 0.9), face(50.0, 0.8)]);
        let scores: Vec<f32> = kept.iter().map(|f| f.score).collect();
        assert_eq!(scores, [0.9, 0.8]);
    }
}
