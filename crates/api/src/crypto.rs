use anyhow::{Context, anyhow, ensure};
use argon2::Argon2;
use argon2::password_hash::phc::PasswordHash;
use argon2::password_hash::{PasswordHasher, PasswordVerifier};
use chacha20poly1305::aead::{Aead, KeyInit, Payload};
use chacha20poly1305::{ChaCha20Poly1305, Key, Nonce};
use sha2::{Digest, Sha256};
use tokio::sync::Semaphore;
use uuid::Uuid;

const NONCE_LEN: usize = 12;

pub(crate) fn hash_password_blocking(password: &str) -> anyhow::Result<String> {
    Ok(Argon2::default()
        .hash_password(password.as_bytes())
        .map_err(|e| anyhow!("password hashing failed: {e}"))?
        .to_string())
}

pub(crate) async fn hash_password(limit: &Semaphore, password: String) -> anyhow::Result<String> {
    let _permit = limit.acquire().await?;
    tokio::task::spawn_blocking(move || hash_password_blocking(&password)).await?
}

pub(crate) async fn verify_password(
    limit: &Semaphore,
    password: String,
    hash: Option<String>,
) -> anyhow::Result<bool> {
    let _permit = limit.acquire().await?;
    tokio::task::spawn_blocking(move || {
        let Some(hash) = hash else {
            hash_password_blocking(&password)?;
            return Ok(false);
        };
        let parsed = PasswordHash::new(&hash).map_err(|e| anyhow!("stored hash: {e}"))?;
        Ok(Argon2::default()
            .verify_password(password.as_bytes(), &parsed)
            .is_ok())
    })
    .await?
}

pub(crate) fn random_token() -> [u8; 32] {
    rand::random()
}

pub(crate) fn digest(token: &[u8]) -> Vec<u8> {
    Sha256::digest(token).to_vec()
}

fn binding(template_id: Uuid, student_id: Uuid) -> [u8; 32] {
    let mut out = [0; 32];
    out[..16].copy_from_slice(template_id.as_bytes());
    out[16..].copy_from_slice(student_id.as_bytes());
    out
}

pub(crate) fn seal(
    key: &[u8; 32],
    template_id: Uuid,
    student_id: Uuid,
    plain: &[u8],
) -> anyhow::Result<Vec<u8>> {
    let nonce: [u8; NONCE_LEN] = rand::random();
    let sealed = ChaCha20Poly1305::new(&Key::from(*key))
        .encrypt(
            &Nonce::from(nonce),
            Payload {
                msg: plain,
                aad: &binding(template_id, student_id),
            },
        )
        .map_err(|_| anyhow!("sealing failed"))?;
    Ok([nonce.as_slice(), &sealed].concat())
}

pub(crate) fn open(
    key: &[u8; 32],
    template_id: Uuid,
    student_id: Uuid,
    sealed: &[u8],
) -> anyhow::Result<Vec<u8>> {
    ensure!(sealed.len() > NONCE_LEN, "sealed template is truncated");
    let (nonce, body) = sealed.split_at(NONCE_LEN);
    let nonce: [u8; NONCE_LEN] = nonce.try_into().context("nonce")?;
    ChaCha20Poly1305::new(&Key::from(*key))
        .decrypt(
            &Nonce::from(nonce),
            Payload {
                msg: body,
                aad: &binding(template_id, student_id),
            },
        )
        .map_err(|_| anyhow!("template {template_id} cannot be opened with this key"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sealed_templates_are_bound_to_their_owner() {
        let (key, id, student) = ([7; 32], Uuid::now_v7(), Uuid::now_v7());
        let sealed = seal(&key, id, student, b"face").unwrap();
        assert!(!sealed.windows(4).any(|w| w == b"face"));
        assert_eq!(open(&key, id, student, &sealed).unwrap(), b"face");
        assert!(open(&key, id, Uuid::now_v7(), &sealed).is_err());
        assert!(open(&[8; 32], id, student, &sealed).is_err());
        assert!(open(&key, id, student, &sealed[..5]).is_err());
    }

    #[tokio::test]
    async fn passwords_verify() {
        let limit = Semaphore::new(1);
        let hash = hash_password(&limit, "correct horse".into()).await.unwrap();
        assert!(hash.starts_with("$argon2id$"));
        let check = |p: &str, h: Option<String>| verify_password(&limit, p.to_owned(), h);
        assert!(check("correct horse", Some(hash.clone())).await.unwrap());
        assert!(!check("wrong", Some(hash)).await.unwrap());
        assert!(!check("any", None).await.unwrap());
    }
}
