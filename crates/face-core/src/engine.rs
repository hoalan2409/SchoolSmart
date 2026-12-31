use crate::align::align_face;
use crate::{
    Detector, Embedding, Face, Gallery, GalleryMatch, LivenessModel, MatchPolicy, Quality,
    QualityIssue, QualityPolicy, Recognizer, Result, RgbImage,
};

pub struct ModelSet<'a> {
    pub detector: &'a [u8],
    pub recognizer: &'a [u8],
    pub liveness: &'a [u8],
}

#[derive(Debug, Clone, Copy)]
pub struct EngineConfig {
    pub min_detection_score: f32,
    pub min_liveness: f32,
    pub quality: QualityPolicy,
    pub matching: MatchPolicy,
}

impl Default for EngineConfig {
    fn default() -> Self {
        Self {
            min_detection_score: 0.7,
            min_liveness: 0.6,
            quality: QualityPolicy::default(),
            matching: MatchPolicy::default(),
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
pub enum FrameStatus {
    NoFace,
    MultipleFaces,
    PoorQuality(QualityIssue),
    Spoof,
    Accepted,
}

#[derive(Debug, Clone)]
pub struct Analysis {
    pub status: FrameStatus,
    pub face: Option<Face>,
    pub quality: Option<Quality>,
    pub liveness: Option<f32>,
    pub embedding: Option<Embedding>,
}

impl Analysis {
    fn rejected(status: FrameStatus, face: Option<Face>) -> Self {
        Self {
            status,
            face,
            quality: None,
            liveness: None,
            embedding: None,
        }
    }
}

pub struct FaceEngine {
    detector: Detector,
    recognizer: Recognizer,
    liveness: LivenessModel,
    config: EngineConfig,
}

impl FaceEngine {
    pub fn load(models: &ModelSet<'_>, config: EngineConfig) -> Result<Self> {
        Ok(Self {
            detector: Detector::load(models.detector, config.min_detection_score)?,
            recognizer: Recognizer::load(models.recognizer)?,
            liveness: LivenessModel::load(models.liveness)?,
            config,
        })
    }

    pub fn analyze(&self, image: &RgbImage) -> Result<Analysis> {
        let mut faces = self.detector.detect(image)?;
        faces.sort_by(|a, b| b.area().total_cmp(&a.area()));
        let Some(face) = faces.first().cloned() else {
            return Ok(Analysis::rejected(FrameStatus::NoFace, None));
        };
        if faces.get(1).is_some_and(|f| f.area() > face.area() * 0.4) {
            return Ok(Analysis::rejected(FrameStatus::MultipleFaces, Some(face)));
        }
        let Some(aligned) = align_face(image, &face) else {
            return Ok(Analysis::rejected(FrameStatus::NoFace, None));
        };
        let quality = Quality::measure(&face, &aligned);
        let mut analysis = Analysis {
            quality: Some(quality),
            ..Analysis::rejected(FrameStatus::Accepted, Some(face.clone()))
        };
        if let Some(issue) = quality.issue(&self.config.quality) {
            analysis.status = FrameStatus::PoorQuality(issue);
            return Ok(analysis);
        }
        let liveness = self.liveness.real_probability(image, &face)?;
        analysis.liveness = Some(liveness);
        if liveness < self.config.min_liveness {
            analysis.status = FrameStatus::Spoof;
            return Ok(analysis);
        }
        analysis.embedding = Some(self.recognizer.embed_aligned(&aligned)?);
        Ok(analysis)
    }

    pub fn identify(&self, gallery: &Gallery, embedding: &Embedding) -> Option<GalleryMatch> {
        gallery.identify(embedding, &self.config.matching)
    }
}
