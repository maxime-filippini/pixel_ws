import gleam/json
import gleeunit
import pixel_ws/execute_command.{Exit, Resize}
import pixel_ws/non_negative_int

pub fn main() -> Nil {
  gleeunit.main()
}

pub fn non_negative_int_accepts_zero_test() {
  let assert Ok(value) = non_negative_int.new(0)

  assert non_negative_int.to_int(value) == 0
}

pub fn non_negative_int_rejects_negative_values_test() {
  let assert Error(Nil) = non_negative_int.new(-1)
}

pub fn non_negative_int_decoder_accepts_positive_json_int_test() {
  let assert Ok(value) = json.parse("42", non_negative_int.decoder())

  assert non_negative_int.to_int(value) == 42
}

pub fn non_negative_int_decoder_rejects_negative_json_int_test() {
  let assert Error(_) = json.parse("-1", non_negative_int.decoder())
}

pub fn resize_control_frame_decodes_non_negative_dimensions_test() {
  let assert Ok(Resize(cols: cols, rows: rows)) =
    execute_command.decode_control_frame(
      "{\"type\":\"resize\",\"cols\":80,\"rows\":24}",
    )

  assert non_negative_int.to_int(cols) == 80
  assert non_negative_int.to_int(rows) == 24
}

pub fn exit_control_frame_decodes_exit_code_test() {
  let assert Ok(Exit(exit_code: 2)) =
    execute_command.decode_control_frame("{\"type\":\"exit\",\"exit_code\":2}")
}

pub fn unknown_control_frame_type_fails_to_decode_test() {
  let assert Error(_) =
    execute_command.decode_control_frame("{\"type\":\"something_new\"}")
}
