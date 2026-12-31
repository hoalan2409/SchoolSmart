use crate::{Face, RgbImage};

pub(crate) const ALIGNED_SIZE: usize = 112;

const REFERENCE: [[f32; 2]; 5] = [
    [38.2946, 51.6963],
    [73.5318, 51.5014],
    [56.0252, 71.7366],
    [41.5493, 92.3655],
    [70.7299, 92.2041],
];

#[derive(Debug, Clone, Copy)]
pub struct SimilarityTransform {
    a: f32,
    b: f32,
    tx: f32,
    ty: f32,
}

impl SimilarityTransform {
    pub fn estimate(from: &[[f32; 2]; 5], to: &[[f32; 2]; 5]) -> Option<Self> {
        let mean = |points: &[[f32; 2]; 5]| {
            let sum = points
                .iter()
                .fold([0.0, 0.0], |acc, p| [acc[0] + p[0], acc[1] + p[1]]);
            [sum[0] / 5.0, sum[1] / 5.0]
        };
        let from_mean = mean(from);
        let to_mean = mean(to);
        let (mut dot, mut cross, mut norm) = (0.0, 0.0, 0.0);
        for (f, t) in from.iter().zip(to) {
            let (fx, fy) = (f[0] - from_mean[0], f[1] - from_mean[1]);
            let (tx, ty) = (t[0] - to_mean[0], t[1] - to_mean[1]);
            dot += fx * tx + fy * ty;
            cross += fx * ty - fy * tx;
            norm += fx * fx + fy * fy;
        }
        if norm < 1e-3 {
            return None;
        }
        let (a, b) = (dot / norm, cross / norm);
        if a * a + b * b < 1e-9 {
            return None;
        }
        Some(Self {
            a,
            b,
            tx: to_mean[0] - a * from_mean[0] + b * from_mean[1],
            ty: to_mean[1] - b * from_mean[0] - a * from_mean[1],
        })
    }

    pub fn apply(&self, [x, y]: [f32; 2]) -> [f32; 2] {
        [
            self.a * x - self.b * y + self.tx,
            self.b * x + self.a * y + self.ty,
        ]
    }

    pub fn apply_inverse(&self, [x, y]: [f32; 2]) -> [f32; 2] {
        let det = self.a * self.a + self.b * self.b;
        let (x, y) = (x - self.tx, y - self.ty);
        [
            (self.a * x + self.b * y) / det,
            (self.a * y - self.b * x) / det,
        ]
    }
}

pub fn align_face(image: &RgbImage, face: &Face) -> Option<RgbImage> {
    let transform = SimilarityTransform::estimate(&face.landmarks, &REFERENCE)?;
    let mut data = Vec::with_capacity(ALIGNED_SIZE * ALIGNED_SIZE * 3);
    for y in 0..ALIGNED_SIZE {
        for x in 0..ALIGNED_SIZE {
            let [sx, sy] = transform.apply_inverse([x as f32, y as f32]);
            data.extend(image.sample(sx, sy).map(|v| v.round() as u8));
        }
    }
    RgbImage::new(ALIGNED_SIZE, ALIGNED_SIZE, data).ok()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn recovers_rotation_scale_and_translation() {
        let expected = SimilarityTransform {
            a: 1.2,
            b: -0.7,
            tx: 14.0,
            ty: -3.0,
        };
        let moved = REFERENCE.map(|p| expected.apply(p));
        let found = SimilarityTransform::estimate(&REFERENCE, &moved).unwrap();
        for p in REFERENCE {
            let [x, y] = found.apply(p);
            let [ex, ey] = expected.apply(p);
            assert!((x - ex).abs() < 1e-3 && (y - ey).abs() < 1e-3);
            let [bx, by] = found.apply_inverse([x, y]);
            assert!((bx - p[0]).abs() < 1e-3 && (by - p[1]).abs() < 1e-3);
        }
    }

    #[test]
    fn rejects_collapsed_landmarks() {
        assert!(SimilarityTransform::estimate(&[[5.0, 5.0]; 5], &REFERENCE).is_none());
    }
}
