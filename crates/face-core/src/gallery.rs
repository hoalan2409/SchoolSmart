use std::collections::HashMap;

use crate::Embedding;
use crate::recognizer::{EMBEDDING_DIM, dot};

#[derive(Debug, Clone, Copy)]
pub struct MatchPolicy {
    pub min_similarity: f32,
    pub min_margin: f32,
}

impl Default for MatchPolicy {
    fn default() -> Self {
        Self {
            min_similarity: 0.45,
            min_margin: 0.06,
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct GalleryMatch {
    pub person_id: String,
    pub similarity: f32,
    pub margin: f32,
}

#[derive(Debug, Default)]
pub struct Gallery {
    people: Vec<String>,
    index: HashMap<String, usize>,
    owners: Vec<usize>,
    vectors: Vec<f32>,
}

impl Gallery {
    pub fn insert(&mut self, person_id: &str, embedding: &Embedding) {
        let owner = *self.index.entry(person_id.to_owned()).or_insert_with(|| {
            self.people.push(person_id.to_owned());
            self.people.len() - 1
        });
        self.owners.push(owner);
        self.vectors.extend_from_slice(embedding.values());
    }

    pub fn people(&self) -> usize {
        self.people.len()
    }

    pub fn is_empty(&self) -> bool {
        self.owners.is_empty()
    }

    pub fn nearest(&self, query: &Embedding) -> Option<GalleryMatch> {
        let mut best: Option<(usize, f32)> = None;
        let mut runner_up = -1f32;
        for (owner, vector) in self
            .owners
            .iter()
            .zip(self.vectors.as_chunks::<EMBEDDING_DIM>().0)
        {
            let similarity = dot(query.values(), vector);
            match best {
                Some((current, score)) if current == *owner => {
                    best = Some((current, score.max(similarity)));
                }
                Some((_, score)) if similarity <= score => runner_up = runner_up.max(similarity),
                _ => {
                    runner_up = best.map_or(runner_up, |(_, score)| runner_up.max(score));
                    best = Some((*owner, similarity));
                }
            }
        }
        best.map(|(owner, similarity)| GalleryMatch {
            person_id: self.people[owner].clone(),
            similarity,
            margin: similarity - runner_up,
        })
    }

    pub fn identify(&self, query: &Embedding, policy: &MatchPolicy) -> Option<GalleryMatch> {
        self.nearest(query)
            .filter(|m| m.similarity >= policy.min_similarity && m.margin >= policy.min_margin)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn vector(parts: &[(usize, f32)]) -> Embedding {
        let mut values = vec![0.0; EMBEDDING_DIM];
        for (i, v) in parts {
            values[*i] = *v;
        }
        Embedding::new(values).unwrap()
    }

    #[test]
    fn margin_ignores_other_templates_of_the_same_person() {
        for order in [["a", "a", "b"], ["b", "a", "a"], ["a", "b", "a"]] {
            let mut gallery = Gallery::default();
            let mut seen_a = false;
            for id in order {
                let e = match (id, seen_a) {
                    ("a", false) => vector(&[(0, 1.0)]),
                    ("a", true) => vector(&[(0, 1.0), (1, 0.1)]),
                    _ => vector(&[(0, 0.5), (2, 1.0)]),
                };
                seen_a |= id == "a";
                gallery.insert(id, &e);
            }
            let found = gallery.nearest(&vector(&[(0, 1.0)])).unwrap();
            assert_eq!(found.person_id, "a");
            assert!((found.margin - (1.0 - 0.4472)).abs() < 1e-3, "{found:?}");
        }
    }

    #[test]
    fn rejects_strangers_and_lookalikes() {
        let policy = MatchPolicy::default();
        let mut gallery = Gallery::default();
        assert!(gallery.identify(&vector(&[(0, 1.0)]), &policy).is_none());
        gallery.insert("a", &vector(&[(0, 1.0)]));
        assert!(gallery.identify(&vector(&[(5, 1.0)]), &policy).is_none());
        assert!(gallery.identify(&vector(&[(0, 1.0)]), &policy).is_some());
        gallery.insert("twin", &vector(&[(0, 1.0), (1, 0.05)]));
        assert!(gallery.identify(&vector(&[(0, 1.0)]), &policy).is_none());
    }
}
