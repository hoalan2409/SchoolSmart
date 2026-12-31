use tract_onnx::prelude::*;

use crate::align::{ALIGNED_SIZE, align_face};
use crate::model::Network;
use crate::{Face, FaceError, Result, RgbImage};

pub const EMBEDDING_DIM: usize = 128;
pub const MODEL_ID: &str = "sface-2021dec";

#[derive(Debug, Clone, PartialEq)]
pub struct Embedding(Vec<f32>);

impl Embedding {
    pub fn new(mut values: Vec<f32>) -> Result<Self> {
        if values.len() != EMBEDDING_DIM {
            return Err(FaceError::InvalidEmbedding(format!(
                "expected {EMBEDDING_DIM} values, got {}",
                values.len()
            )));
        }
        let norm = values.iter().map(|v| v * v).sum::<f32>().sqrt();
        if !norm.is_finite() || norm < 1e-6 {
            return Err(FaceError::InvalidEmbedding("degenerate vector".into()));
        }
        values.iter_mut().for_each(|v| *v /= norm);
        Ok(Self(values))
    }

    pub fn values(&self) -> &[f32] {
        &self.0
    }

    pub fn similarity(&self, other: &Self) -> f32 {
        dot(&self.0, &other.0)
    }
}

pub(crate) fn dot(a: &[f32], b: &[f32]) -> f32 {
    let mut lanes = [0f32; 16];
    for (a, b) in a.as_chunks::<16>().0.iter().zip(b.as_chunks::<16>().0) {
        for i in 0..16 {
            lanes[i] += a[i] * b[i];
        }
    }
    lanes.iter().sum()
}

pub struct Recognizer {
    network: Network,
}

impl Recognizer {
    pub fn load(model: &[u8]) -> Result<Self> {
        Ok(Self {
            network: Network::load(model, ALIGNED_SIZE, ALIGNED_SIZE)?,
        })
    }

    pub fn embed(&self, image: &RgbImage, face: &Face) -> Result<Embedding> {
        let aligned = align_face(image, face)
            .ok_or_else(|| FaceError::InvalidFrame("landmarks are degenerate".into()))?;
        self.embed_aligned(&aligned)
    }

    pub(crate) fn embed_aligned(&self, aligned: &RgbImage) -> Result<Embedding> {
        let plane = ALIGNED_SIZE * ALIGNED_SIZE;
        let mut input = vec![0f32; 3 * plane];
        for (i, pixel) in aligned.data().as_chunks::<3>().0.iter().enumerate() {
            for channel in 0..3 {
                input[channel * plane + i] = f32::from(pixel[channel]);
            }
        }
        let output = self.network.run(Tensor::from_shape(
            &[1, 3, ALIGNED_SIZE, ALIGNED_SIZE],
            &input,
        )?)?;
        Embedding::new(output[0].view().as_slice::<f32>()?.to_vec())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn normalizes_and_validates() {
        let e = Embedding::new(vec![3.0; EMBEDDING_DIM]).unwrap();
        assert!((e.similarity(&e) - 1.0).abs() < 1e-5);
        assert!(Embedding::new(vec![1.0; 5]).is_err());
        assert!(Embedding::new(vec![0.0; EMBEDDING_DIM]).is_err());
        assert!(Embedding::new(vec![f32::NAN; EMBEDDING_DIM]).is_err());
    }
}
