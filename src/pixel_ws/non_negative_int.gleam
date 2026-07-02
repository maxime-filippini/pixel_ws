import gleam/dynamic/decode

pub opaque type NonNegativeInt {
  NonNegativeInt(raw: Int)
}

pub fn new(v: Int) -> Result(NonNegativeInt, Nil) {
  case v >= 0 {
    True -> Ok(NonNegativeInt(v))
    False -> Error(Nil)
  }
}

pub fn decoder() -> decode.Decoder(NonNegativeInt) {
  use int <- decode.then(decode.int)

  case int >= 0 {
    True -> decode.success(NonNegativeInt(int))
    False -> decode.failure(NonNegativeInt(0), "a non negative integer")
  }
}

pub fn to_int(v: NonNegativeInt) -> Int {
  v.raw
}
