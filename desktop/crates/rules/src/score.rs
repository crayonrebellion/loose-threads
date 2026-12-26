/// The scores of all rounds. A match needs the target score and a lead of two points.
#[derive(Clone, Debug)]
pub struct Match {
    pub scores: Vec<u32>,
    pub target: u32,
}

impl Match {
    pub const LEAD: u32 = 2;

    pub fn new(players: usize, target: u32) -> Self {
        Self { scores: vec![0; players], target }
    }

    pub fn add_point(&mut self, player: usize) {
        self.scores[player] += 1;
    }

    pub fn winner(&self) -> Option<usize> {
        let first = (0..self.scores.len()).rev().max_by_key(|i| self.scores[*i])?;
        let best = self.scores[first];
        let second = self.scores.iter().enumerate().filter(|(i, _)| *i != first).map(|(_, s)| *s).max();
        (best >= self.target && second.is_none_or(|s| best - s >= Self::LEAD)).then_some(first)
    }
}
