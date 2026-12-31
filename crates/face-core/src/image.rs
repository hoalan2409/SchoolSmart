use crate::{FaceError, Result};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PixelFormat {
    Rgb,
    Bgra,
    Nv21,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Rotation {
    None,
    Cw90,
    Cw180,
    Cw270,
}

impl Rotation {
    pub fn from_degrees(degrees: i32) -> Self {
        match degrees.rem_euclid(360) {
            45..135 => Self::Cw90,
            135..225 => Self::Cw180,
            225..315 => Self::Cw270,
            _ => Self::None,
        }
    }
}

#[derive(Debug, Clone)]
pub struct RgbImage {
    width: usize,
    height: usize,
    data: Vec<u8>,
}

impl RgbImage {
    pub fn new(width: usize, height: usize, data: Vec<u8>) -> Result<Self> {
        if width == 0 || height == 0 || data.len() != width * height * 3 {
            return Err(FaceError::InvalidFrame(format!(
                "{width}x{height} does not match {} bytes",
                data.len()
            )));
        }
        Ok(Self {
            width,
            height,
            data,
        })
    }

    pub fn from_frame(
        bytes: &[u8],
        width: usize,
        height: usize,
        stride: usize,
        format: PixelFormat,
        rotation: Rotation,
    ) -> Result<Self> {
        let row_bytes = match format {
            PixelFormat::Rgb => width * 3,
            PixelFormat::Bgra => width * 4,
            PixelFormat::Nv21 => width,
        };
        let odd = format == PixelFormat::Nv21 && (width % 2 != 0 || height % 2 != 0);
        let needed = match format {
            PixelFormat::Nv21 => stride * height + stride * (height / 2).saturating_sub(1) + width,
            _ => stride * height.saturating_sub(1) + row_bytes,
        };
        if width == 0 || height == 0 || odd || stride < row_bytes || bytes.len() < needed {
            return Err(FaceError::InvalidFrame(format!(
                "{width}x{height} stride {stride} {format:?} needs {needed} bytes, got {}",
                bytes.len()
            )));
        }

        let (out_width, out_height) = match rotation {
            Rotation::None | Rotation::Cw180 => (width, height),
            Rotation::Cw90 | Rotation::Cw270 => (height, width),
        };
        let mut data = vec![0u8; width * height * 3];
        for y in 0..height {
            for x in 0..width {
                let rgb = match format {
                    PixelFormat::Rgb => {
                        let i = y * stride + x * 3;
                        [bytes[i], bytes[i + 1], bytes[i + 2]]
                    }
                    PixelFormat::Bgra => {
                        let i = y * stride + x * 4;
                        [bytes[i + 2], bytes[i + 1], bytes[i]]
                    }
                    PixelFormat::Nv21 => {
                        let luma = bytes[y * stride + x];
                        let chroma = stride * height + (y / 2) * stride + (x & !1);
                        yuv_to_rgb(luma, bytes[chroma + 1], bytes[chroma])
                    }
                };
                let (ox, oy) = match rotation {
                    Rotation::None => (x, y),
                    Rotation::Cw90 => (height - 1 - y, x),
                    Rotation::Cw180 => (width - 1 - x, height - 1 - y),
                    Rotation::Cw270 => (y, width - 1 - x),
                };
                let o = (oy * out_width + ox) * 3;
                data[o..o + 3].copy_from_slice(&rgb);
            }
        }
        Self::new(out_width, out_height, data)
    }

    pub fn width(&self) -> usize {
        self.width
    }

    pub fn height(&self) -> usize {
        self.height
    }

    pub fn data(&self) -> &[u8] {
        &self.data
    }

    pub(crate) fn sample(&self, x: f32, y: f32) -> [f32; 3] {
        if x <= -1.0 || y <= -1.0 || x >= self.width as f32 || y >= self.height as f32 {
            return [0.0; 3];
        }
        let x0 = x.floor();
        let y0 = y.floor();
        let fx = x - x0;
        let fy = y - y0;
        let (x0, y0) = (x0 as isize, y0 as isize);
        let mut out = [0.0; 3];
        for (dx, dy, weight) in [
            (0, 0, (1.0 - fx) * (1.0 - fy)),
            (1, 0, fx * (1.0 - fy)),
            (0, 1, (1.0 - fx) * fy),
            (1, 1, fx * fy),
        ] {
            let (px, py) = (x0 + dx, y0 + dy);
            if px < 0 || py < 0 || px >= self.width as isize || py >= self.height as isize {
                continue;
            }
            let i = (py as usize * self.width + px as usize) * 3;
            for (channel, value) in out.iter_mut().enumerate() {
                *value += f32::from(self.data[i + channel]) * weight;
            }
        }
        out
    }
}

fn yuv_to_rgb(y: u8, u: u8, v: u8) -> [u8; 3] {
    let y = i32::from(y) << 10;
    let u = i32::from(u) - 128;
    let v = i32::from(v) - 128;
    let clamp = |value: i32| (value >> 10).clamp(0, 255) as u8;
    [
        clamp(y + 1436 * v),
        clamp(y - 352 * u - 731 * v),
        clamp(y + 1815 * u),
    ]
}

#[cfg(test)]
mod tests {
    use super::*;

    fn pixels(image: &RgbImage) -> Vec<u8> {
        image.data().chunks(3).map(|p| p[0]).collect()
    }

    #[test]
    fn rotates_clockwise() {
        let bytes: Vec<u8> = (1..=6).flat_map(|v| [v, v, v]).collect();
        let rotate = |r| RgbImage::from_frame(&bytes, 3, 2, 9, PixelFormat::Rgb, r).unwrap();
        assert_eq!(pixels(&rotate(Rotation::Cw90)), [4, 1, 5, 2, 6, 3]);
        assert_eq!(pixels(&rotate(Rotation::Cw180)), [6, 5, 4, 3, 2, 1]);
        assert_eq!(pixels(&rotate(Rotation::Cw270)), [3, 6, 2, 5, 1, 4]);
        assert_eq!(rotate(Rotation::Cw90).width(), 2);
    }

    #[test]
    fn converts_nv21_and_skips_row_padding() {
        let bytes = [76, 76, 0, 0, 76, 76, 0, 0, 255, 85, 0, 0];
        let image =
            RgbImage::from_frame(&bytes, 2, 2, 4, PixelFormat::Nv21, Rotation::None).unwrap();
        for p in image.data().chunks(3) {
            assert!(p[0] > 250 && p[1] < 5 && p[2] < 5, "{p:?}");
        }
    }

    #[test]
    fn converts_bgra() {
        let image =
            RgbImage::from_frame(&[1, 2, 3, 255], 1, 1, 4, PixelFormat::Bgra, Rotation::None)
                .unwrap();
        assert_eq!(image.data(), [3, 2, 1]);
    }

    #[test]
    fn rejects_short_buffers() {
        for format in [PixelFormat::Rgb, PixelFormat::Bgra, PixelFormat::Nv21] {
            assert!(RgbImage::from_frame(&[0; 8], 4, 4, 16, format, Rotation::None).is_err());
        }
        assert!(RgbImage::from_frame(&[], 0, 0, 0, PixelFormat::Rgb, Rotation::None).is_err());
    }
}
