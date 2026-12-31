use std::sync::{Mutex, PoisonError, RwLock};

use face_core::{
    Analysis, Embedding, EngineConfig, FaceEngine, FrameStatus, Gallery, MODEL_ID, MatchTracker,
    ModelSet, PixelFormat, QualityIssue, RgbImage, Rotation,
};
use flutter_rust_bridge::frb;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FrameFormat {
    Bgra,
    Nv21,
    Rgb,
}

pub struct CameraFrame {
    pub bytes: Vec<u8>,
    pub width: u32,
    pub height: u32,
    pub stride: u32,
    pub rotation_degrees: i32,
    pub format: FrameFormat,
}

pub struct FaceTemplate {
    pub student_id: String,
    pub embedding: Vec<f32>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FaceFeedback {
    NoFace,
    MultipleFaces,
    MoveCloser,
    LookStraight,
    TooDark,
    TooBright,
    HoldStill,
    NotLive,
    Unknown,
    Verifying,
    Confirmed,
}

pub struct Recognition {
    pub feedback: FaceFeedback,
    pub student_id: Option<String>,
    pub similarity: Option<f32>,
}

pub struct Capture {
    pub feedback: FaceFeedback,
    pub embedding: Option<Vec<f32>>,
}

#[frb(sync)]
pub fn model_id() -> String {
    MODEL_ID.to_owned()
}

#[frb(opaque)]
pub struct FaceSession {
    engine: FaceEngine,
    gallery: RwLock<Gallery>,
    tracker: Mutex<MatchTracker>,
}

impl FaceSession {
    pub fn load(
        detector: Vec<u8>,
        recognizer: Vec<u8>,
        liveness: Vec<u8>,
    ) -> anyhow::Result<FaceSession> {
        let models = ModelSet {
            detector: &detector,
            recognizer: &recognizer,
            liveness: &liveness,
        };
        Ok(Self {
            engine: FaceEngine::load(&models, EngineConfig::default())?,
            gallery: RwLock::default(),
            tracker: Mutex::default(),
        })
    }

    pub fn set_gallery(&self, templates: Vec<FaceTemplate>) -> anyhow::Result<u32> {
        let mut gallery = Gallery::default();
        for template in templates {
            gallery.insert(&template.student_id, &Embedding::new(template.embedding)?);
        }
        let people = u32::try_from(gallery.people())?;
        *self.gallery.write().unwrap_or_else(PoisonError::into_inner) = gallery;
        self.tracker
            .lock()
            .unwrap_or_else(PoisonError::into_inner)
            .reset();
        Ok(people)
    }

    pub fn recognize(&self, frame: CameraFrame) -> anyhow::Result<Recognition> {
        let analysis = self.analyze(&frame)?;
        let gallery = self.gallery.read().unwrap_or_else(PoisonError::into_inner);
        let found = analysis
            .embedding
            .as_ref()
            .and_then(|e| self.engine.identify(&gallery, e));
        let confirmed = self
            .tracker
            .lock()
            .unwrap_or_else(PoisonError::into_inner)
            .observe(found.as_ref().map(|m| m.person_id.as_str()));
        let feedback = match (rejection(&analysis), &found, &confirmed) {
            (Some(reason), _, _) => reason,
            (None, None, _) => FaceFeedback::Unknown,
            (None, Some(_), None) => FaceFeedback::Verifying,
            (None, Some(_), Some(_)) => FaceFeedback::Confirmed,
        };
        Ok(Recognition {
            feedback,
            similarity: found.map(|m| m.similarity),
            student_id: confirmed,
        })
    }

    pub fn capture(&self, frame: CameraFrame) -> anyhow::Result<Capture> {
        let analysis = self.analyze(&frame)?;
        Ok(Capture {
            feedback: rejection(&analysis).unwrap_or(FaceFeedback::Confirmed),
            embedding: analysis.embedding.map(|e| e.values().to_vec()),
        })
    }

    fn analyze(&self, frame: &CameraFrame) -> anyhow::Result<Analysis> {
        let image = RgbImage::from_frame(
            &frame.bytes,
            frame.width as usize,
            frame.height as usize,
            frame.stride as usize,
            match frame.format {
                FrameFormat::Bgra => PixelFormat::Bgra,
                FrameFormat::Nv21 => PixelFormat::Nv21,
                FrameFormat::Rgb => PixelFormat::Rgb,
            },
            Rotation::from_degrees(frame.rotation_degrees),
        )?;
        Ok(self.engine.analyze(&image)?)
    }
}

fn rejection(analysis: &Analysis) -> Option<FaceFeedback> {
    match analysis.status {
        FrameStatus::Accepted => None,
        FrameStatus::NoFace => Some(FaceFeedback::NoFace),
        FrameStatus::MultipleFaces => Some(FaceFeedback::MultipleFaces),
        FrameStatus::Spoof => Some(FaceFeedback::NotLive),
        FrameStatus::PoorQuality(issue) => Some(match issue {
            QualityIssue::TooSmall => FaceFeedback::MoveCloser,
            QualityIssue::NotFrontal => FaceFeedback::LookStraight,
            QualityIssue::TooDark => FaceFeedback::TooDark,
            QualityIssue::TooBright => FaceFeedback::TooBright,
            QualityIssue::Blurry => FaceFeedback::HoldStill,
        }),
    }
}
