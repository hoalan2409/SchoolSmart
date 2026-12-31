use std::io::Cursor;
use std::sync::Arc;

use tract_onnx::prelude::*;

use crate::Result;

pub(crate) struct Network {
    plan: Arc<TypedRunnableModel>,
}

impl Network {
    pub(crate) fn load(bytes: &[u8], width: usize, height: usize) -> Result<Self> {
        let plan = tract_onnx::onnx()
            .model_for_read(&mut Cursor::new(bytes))?
            .with_input_fact(0, f32::fact([1, 3, height, width]).into())?
            .into_optimized()?
            .into_runnable()?;
        Ok(Self { plan })
    }

    pub(crate) fn run(&self, input: Tensor) -> Result<TVec<TValue>> {
        Ok(self.plan.run(tvec!(input.into()))?)
    }
}
