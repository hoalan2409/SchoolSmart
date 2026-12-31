mod align;
mod detector;
mod engine;
mod gallery;
mod image;
mod liveness;
mod model;
mod quality;
mod recognizer;
mod tracker;

pub use align::{SimilarityTransform, align_face};
pub use detector::{Detector, Face};
pub use engine::{Analysis, EngineConfig, FaceEngine, FrameStatus, ModelSet};
pub use gallery::{Gallery, GalleryMatch, MatchPolicy};
pub use image::{PixelFormat, RgbImage, Rotation};
pub use liveness::LivenessModel;
pub use quality::{Quality, QualityIssue, QualityPolicy};
pub use recognizer::{EMBEDDING_DIM, Embedding, MODEL_ID, Recognizer};
pub use tracker::MatchTracker;

#[derive(Debug, thiserror::Error)]
pub enum FaceError {
    #[error("model error: {0}")]
    Model(String),
    #[error("invalid frame: {0}")]
    InvalidFrame(String),
    #[error("invalid embedding: {0}")]
    InvalidEmbedding(String),
}

impl From<tract_onnx::prelude::TractError> for FaceError {
    fn from(error: tract_onnx::prelude::TractError) -> Self {
        Self::Model(format!("{error:#}"))
    }
}

pub type Result<T> = std::result::Result<T, FaceError>;
