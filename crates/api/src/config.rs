use anyhow::{Context, ensure};
use base64::Engine;
use base64::engine::general_purpose::STANDARD;
use jsonwebtoken::{DecodingKey, EncodingKey};

pub struct Config {
    pub(crate) encoding: EncodingKey,
    pub(crate) decoding: DecodingKey,
    pub(crate) template_key: [u8; 32],
}

impl Config {
    pub fn new(jwt_secret: &str, template_key: &str) -> anyhow::Result<Self> {
        let jwt_secret = STANDARD
            .decode(jwt_secret.trim())
            .context("JWT_SECRET must be base64")?;
        ensure!(
            jwt_secret.len() >= 32,
            "JWT_SECRET must hold at least 32 bytes"
        );
        let template_key = STANDARD
            .decode(template_key.trim())
            .context("TEMPLATE_KEY must be base64")?
            .try_into()
            .map_err(|_| anyhow::anyhow!("TEMPLATE_KEY must hold exactly 32 bytes"))?;
        Ok(Self {
            encoding: EncodingKey::from_secret(&jwt_secret)?,
            decoding: DecodingKey::from_secret(&jwt_secret)?,
            template_key,
        })
    }

    pub fn from_env() -> anyhow::Result<Self> {
        let jwt_secret = std::env::var("JWT_SECRET").context("JWT_SECRET is required")?;
        let template_key = std::env::var("TEMPLATE_KEY").context("TEMPLATE_KEY is required")?;
        Self::new(&jwt_secret, &template_key)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rejects_weak_secrets() {
        let strong = STANDARD.encode([1; 32]);
        assert!(Config::new(&strong, &strong).is_ok());
        assert!(Config::new(&STANDARD.encode([1; 16]), &strong).is_err());
        assert!(Config::new(&strong, &STANDARD.encode([1; 31])).is_err());
        assert!(Config::new("change-me", &strong).is_err());
        assert!(Config::new(&format!("{strong}\r\n"), &strong).is_ok());
    }
}
