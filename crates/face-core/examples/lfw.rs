use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicUsize, Ordering};
use std::time::Instant;

use face_core::{Detector, Embedding, LivenessModel, Recognizer, RgbImage};

fn load(path: &Path) -> RgbImage {
    let image = image::open(path).expect("readable image").to_rgb8();
    let (width, height) = image.dimensions();
    RgbImage::new(width as usize, height as usize, image.into_raw()).expect("valid image")
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let [_, models, root, pairs, limit] = args.as_slice() else {
        panic!("usage: lfw <models-dir> <lfw-dir> <pairs.txt> <pairs-per-block>");
    };
    let limit: usize = limit.parse().expect("number");
    let read = |name: &str| std::fs::read(Path::new(models).join(name)).expect("model file");
    let detector = Detector::load(&read("detector.onnx"), 0.6).expect("detector");
    let recognizer = Recognizer::load(&read("recognizer.onnx")).expect("recognizer");
    let liveness = LivenessModel::load(&read("liveness.onnx")).expect("liveness");

    let photo = |name: &str, index: &str| -> PathBuf {
        let index: usize = index.parse().expect("index");
        Path::new(root)
            .join(name)
            .join(format!("{name}_{index:04}.jpg"))
    };
    let mut jobs = Vec::new();
    let text = std::fs::read_to_string(pairs).expect("pairs");
    for (line_number, line) in text.lines().skip(1).enumerate() {
        if line_number % 300 >= limit {
            continue;
        }
        let parts: Vec<&str> = line.split_whitespace().collect();
        match parts.as_slice() {
            [name, a, b] => jobs.push((photo(name, a), photo(name, b), true)),
            [first, a, second, b] => jobs.push((photo(first, a), photo(second, b), false)),
            _ => {}
        }
    }

    let next = AtomicUsize::new(0);
    let started = Instant::now();
    let results: Vec<(bool, Option<f32>, f32)> = std::thread::scope(|scope| {
        let workers: Vec<_> = (0..8)
            .map(|_| {
                scope.spawn(|| {
                    let mut out = Vec::new();
                    while let Some((a, b, same)) = jobs.get(next.fetch_add(1, Ordering::Relaxed)) {
                        let mut real = 0.0;
                        let mut embed = |path: &Path| -> Option<Embedding> {
                            let image = load(path);
                            let faces = detector.detect(&image).expect("detect");
                            let center = |f: &face_core::Face| {
                                (f.x + f.width / 2.0 - image.width() as f32 / 2.0)
                                    .hypot(f.y + f.height / 2.0 - image.height() as f32 / 2.0)
                            };
                            let face = faces
                                .iter()
                                .min_by(|a, b| center(a).total_cmp(&center(b)))?;
                            real = liveness.real_probability(&image, face).expect("liveness");
                            recognizer.embed(&image, face).ok()
                        };
                        let score = embed(a).zip(embed(b)).map(|(a, b)| a.similarity(&b));
                        out.push((*same, score, real));
                    }
                    out
                })
            })
            .collect();
        workers
            .into_iter()
            .flat_map(|w| w.join().expect("worker"))
            .collect()
    });

    let missed = results.iter().filter(|r| r.1.is_none()).count();
    let same: Vec<f32> = results.iter().filter(|r| r.0).filter_map(|r| r.1).collect();
    let different: Vec<f32> = results
        .iter()
        .filter(|r| !r.0)
        .filter_map(|r| r.1)
        .collect();
    println!(
        "pairs {} missed detections {missed} in {:.1}s",
        results.len(),
        started.elapsed().as_secs_f32()
    );
    for step in 0..=10 {
        let threshold = 0.25 + step as f32 * 0.03;
        let accepted = same.iter().filter(|s| **s >= threshold).count() as f32;
        let wrong = different.iter().filter(|s| **s >= threshold).count() as f32;
        let (tpr, fpr) = (accepted / same.len() as f32, wrong / different.len() as f32);
        println!(
            "threshold {threshold:.2} true-accept {:.2}% false-accept {:.3}% accuracy {:.2}%",
            tpr * 100.0,
            fpr * 100.0,
            (tpr + 1.0 - fpr) * 50.0
        );
    }
    let live = results.iter().filter(|r| r.2 >= 0.6).count() as f32;
    println!(
        "liveness >= 0.6: {:.1}%",
        live / results.len() as f32 * 100.0
    );
}
