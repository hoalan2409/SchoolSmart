use std::collections::VecDeque;

#[derive(Debug)]
pub struct MatchTracker {
    window: usize,
    required: usize,
    recent: VecDeque<Option<String>>,
}

impl Default for MatchTracker {
    fn default() -> Self {
        Self::new(5, 3)
    }
}

impl MatchTracker {
    pub fn new(window: usize, required: usize) -> Self {
        Self {
            window: window.max(1),
            required: required.clamp(1, window.max(1)),
            recent: VecDeque::new(),
        }
    }

    pub fn reset(&mut self) {
        self.recent.clear();
    }

    pub fn observe(&mut self, person_id: Option<&str>) -> Option<String> {
        if self.recent.len() == self.window {
            self.recent.pop_front();
        }
        self.recent.push_back(person_id.map(str::to_owned));
        let candidate = person_id?;
        let mut agreeing = 0;
        for seen in self.recent.iter().flatten() {
            if seen != candidate {
                return None;
            }
            agreeing += 1;
        }
        if agreeing < self.required {
            return None;
        }
        self.reset();
        Some(candidate.to_owned())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn confirms_after_enough_agreement() {
        let mut t = MatchTracker::default();
        assert_eq!(t.observe(Some("a")), None);
        assert_eq!(t.observe(None), None);
        assert_eq!(t.observe(Some("a")), None);
        assert_eq!(t.observe(Some("a")).as_deref(), Some("a"));
        assert_eq!(t.observe(Some("a")), None);
    }

    #[test]
    fn conflicting_identities_block_confirmation() {
        let mut t = MatchTracker::default();
        for id in ["a", "b", "a", "a"] {
            assert_eq!(t.observe(Some(id)), None);
        }
    }

    #[test]
    fn sparse_matches_expire() {
        let mut t = MatchTracker::default();
        for id in [Some("a"), None, None, Some("a"), None, None, Some("a")] {
            assert_eq!(t.observe(id), None);
        }
    }
}
