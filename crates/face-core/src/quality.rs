use crate::{Face, RgbImage};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum QualityIssue {
    TooSmall,
    NotFrontal,
    TooDark,
    TooBright,
    Blurry,
}

#[derive(Debug, Clone, Copy)]
pub struct QualityPolicy {
    pub min_face_size: f32,
    pub max_yaw: f32,
    pub min_brightness: f32,
    pub max_brightness: f32,
    pub min_sharpness: f32,
}

impl Default for QualityPolicy {
    fn default() -> Self {
        Self {
            min_face_size: 80.0,
            max_yaw: 0.35,
            min_brightness: 45.0,
            max_brightness: 225.0,
            min_sharpness: 40.0,
        }
    }
}

#[derive(Debug, Clone, Copy)]
pub struct Quality {
    pub face_size: f32,
    pub yaw: f32,
    pub brightness: f32,
    pub sharpness: f32,
}

impl Quality {
    pub(crate) fn measure(face: &Face, aligned: &RgbImage) -> Self {
        let luma: Vec<f32> = aligned
            .data()
            .as_chunks::<3>()
            .0
            .iter()
            .map(|p| 0.299 * f32::from(p[0]) + 0.587 * f32::from(p[1]) + 0.114 * f32::from(p[2]))
            .collect();
        let (width, height) = (aligned.width(), aligned.height());
        let (mut sum, mut squares, mut count) = (0f32, 0f32, 0f32);
        for y in height / 4..height * 3 / 4 {
            for x in width / 4..width * 3 / 4 {
                let i = y * width + x;
                let value =
                    luma[i - 1] + luma[i + 1] + luma[i - width] + luma[i + width] - 4.0 * luma[i];
                sum += value;
                squares += value * value;
                count += 1.0;
            }
        }
        let mean = sum / count;
        let [right_eye, left_eye, nose, ..] = face.landmarks;
        let eye_distance = (left_eye[0] - right_eye[0]).hypot(left_eye[1] - right_eye[1]);
        let axis = [
            (left_eye[0] - right_eye[0]) / eye_distance.max(1.0),
            (left_eye[1] - right_eye[1]) / eye_distance.max(1.0),
        ];
        let middle = [
            (left_eye[0] + right_eye[0]) / 2.0,
            (left_eye[1] + right_eye[1]) / 2.0,
        ];
        let offset = (nose[0] - middle[0]) * axis[0] + (nose[1] - middle[1]) * axis[1];
        Self {
            face_size: face.width.min(face.height),
            yaw: offset / eye_distance.max(1.0),
            brightness: luma.iter().sum::<f32>() / luma.len() as f32,
            sharpness: squares / count - mean * mean,
        }
    }

    pub fn issue(&self, policy: &QualityPolicy) -> Option<QualityIssue> {
        if self.face_size < policy.min_face_size {
            Some(QualityIssue::TooSmall)
        } else if self.yaw.abs() > policy.max_yaw {
            Some(QualityIssue::NotFrontal)
        } else if self.brightness < policy.min_brightness {
            Some(QualityIssue::TooDark)
        } else if self.brightness > policy.max_brightness {
            Some(QualityIssue::TooBright)
        } else if self.sharpness < policy.min_sharpness {
            Some(QualityIssue::Blurry)
        } else {
            None
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn face(size: f32, nose_x: f32) -> Face {
        Face {
            x: 0.0,
            y: 0.0,
            width: size,
            height: size,
            score: 1.0,
            landmarks: [
                [30.0, 40.0],
                [70.0, 40.0],
                [nose_x, 60.0],
                [35.0, 80.0],
                [65.0, 80.0],
            ],
        }
    }

    fn checker(low: u8, high: u8) -> RgbImage {
        let data = (0..112 * 112)
            .flat_map(|i| {
                [if (i / 112 + i % 112) % 2 == 0 {
                    low
                } else {
                    high
                }; 3]
            })
            .collect();
        RgbImage::new(112, 112, data).unwrap()
    }

    #[test]
    fn reports_the_first_problem() {
        let policy = QualityPolicy::default();
        let issue = |f: Face, i: RgbImage| Quality::measure(&f, &i).issue(&policy);
        assert_eq!(issue(face(120.0, 50.0), checker(90, 150)), None);
        assert_eq!(
            issue(face(40.0, 50.0), checker(90, 150)),
            Some(QualityIssue::TooSmall)
        );
        assert_eq!(
            issue(face(120.0, 72.0), checker(90, 150)),
            Some(QualityIssue::NotFrontal)
        );
        assert_eq!(
            issue(face(120.0, 50.0), checker(0, 30)),
            Some(QualityIssue::TooDark)
        );
        assert_eq!(
            issue(face(120.0, 50.0), checker(240, 255)),
            Some(QualityIssue::TooBright)
        );
        assert_eq!(
            issue(face(120.0, 50.0), checker(120, 120)),
            Some(QualityIssue::Blurry)
        );
    }
}
