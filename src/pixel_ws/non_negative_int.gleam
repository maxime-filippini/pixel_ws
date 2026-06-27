import gleam/dynamic/decode

pub type NonNegativeInt {
  NonNegativeInt(raw: Int)
}

pub fn decoder() -> decode.Decoder(NonNegativeInt) {
  use int <- decode.then(decode.int)

  case int >= 0 {
    True -> decode.success(NonNegativeInt(int))
    False -> decode.failure(NonNegativeInt(0), "a non negative integer")
  }
}
