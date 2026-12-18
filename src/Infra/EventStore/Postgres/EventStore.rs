use std::sync::{Mutex, OnceLock};

pub fn generateLockKeyStr() -> String {
    static STATE: OnceLock<Mutex<LockKeyState>> = OnceLock::new();
    let mut state = STATE
        .get_or_init(|| {
            Mutex::new(LockKeyState {
                process_id: rand::random_range(0..1000),
                counter: 0,
            })
        })
        .lock()
        .expect("lock key state poisoned");
    let milliseconds = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .expect("clock predates Unix epoch")
        .as_millis();
    state.next(milliseconds)
}

// ---------------------------------------------------------------------------
// Lock key sequence state (legacy JS EventStore.js compatibility layer)
//
// Exists to match the JS process-wide random 3-digit suffix and modulo-1000
// sequence so b8x keeps multiple FFI backends (.js, .go, .php, .rs) side by
// side as a multi-target PureScript universality demo (never a constraint in
// a real single-target project).
// ---------------------------------------------------------------------------

struct LockKeyState {
    process_id: u16,
    counter: u16,
}

impl LockKeyState {
    fn next(&mut self, milliseconds: u128) -> String {
        self.counter = (self.counter + 1) % 1000;
        format!("{milliseconds}{:03}{:03}", self.process_id, self.counter)
    }
}

#[cfg(test)]
mod lock_key_tests {
    use super::*;

    #[test]
    fn format_and_wrap_match_js() {
        let mut state = LockKeyState {
            process_id: 7,
            counter: 0,
        };
        assert_eq!(state.next(1720000000000), "1720000000000007001");
        for counter in 2..=1000 {
            assert_eq!(
                state.next(1720000000000),
                format!("1720000000000007{:03}", counter % 1000)
            );
        }
        assert_eq!(state.next(1720000000001), "1720000000001007001");
    }

    #[test]
    fn repeated_calls_read_clock_and_advance_shared_counter() {
        let first = generateLockKeyStr();
        std::thread::sleep(std::time::Duration::from_millis(5));
        let second = generateLockKeyStr();
        let third = generateLockKeyStr();
        let split = first.len() - 6;
        assert!(
            second[..split].parse::<u128>().unwrap() > first[..split].parse::<u128>().unwrap()
        );
        assert_eq!(&first[split..split + 3], &second[split..split + 3]);
        assert_eq!(&second[split..split + 3], &third[split..split + 3]);
        assert_eq!(
            second[split + 3..].parse::<u16>().unwrap(),
            (first[split + 3..].parse::<u16>().unwrap() + 1) % 1000
        );
        assert_eq!(
            third[split + 3..].parse::<u16>().unwrap(),
            (second[split + 3..].parse::<u16>().unwrap() + 1) % 1000
        );
        assert!(third.parse::<i64>().is_ok());
    }
}
