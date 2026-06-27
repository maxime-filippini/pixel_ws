import gleam/dynamic/decode
import gleam/erlang/process.{type Subject}
import gleam/http/request
import gleam/int
import gleam/io
import gleam/json
import gleam/list
import gleam/string

import pixel
import pixel_ws/non_negative_int.{type NonNegativeInt}
import stratus

pub type State =
  Nil

pub type ControlFrame {
  Debug(msg: String, pid: Int, t_ms: Int)
  Resize(cols: NonNegativeInt, rows: NonNegativeInt)
  SessionInfo(
    session_id: String,
    command: String,
    created: Int,
    cols: NonNegativeInt,
    rows: NonNegativeInt,
    is_owner: Bool,
    tty: Bool,
  )
  Exit(exit_code: Int)
  PortOpened(port: Int, address: String, pid: Int)
  PortClosed(port: Int, address: String, pid: Int)
}

fn control_frame_decoder() -> decode.Decoder(ControlFrame) {
  use variant <- decode.field("type", decode.string)
  case variant {
    "debug" -> {
      use msg <- decode.field("msg", decode.string)
      use pid <- decode.field("pid", decode.int)
      use t_ms <- decode.field("t_ms", decode.int)
      decode.success(Debug(msg:, pid:, t_ms:))
    }
    "resize" -> {
      use cols <- decode.field("cols", non_negative_int.decoder())
      use rows <- decode.field("rows", non_negative_int.decoder())
      decode.success(Resize(cols:, rows:))
    }
    "session_info" -> {
      use session_id <- decode.field("session_id", decode.string)
      use command <- decode.field("command", decode.string)
      use created <- decode.field("created", decode.int)
      use cols <- decode.field("cols", non_negative_int.decoder())
      use rows <- decode.field("rows", non_negative_int.decoder())
      use is_owner <- decode.field("is_owner", decode.bool)
      use tty <- decode.field("tty", decode.bool)
      decode.success(SessionInfo(
        session_id:,
        command:,
        created:,
        cols:,
        rows:,
        is_owner:,
        tty:,
      ))
    }
    "exit" -> {
      use exit_code <- decode.field("exit_code", decode.int)
      decode.success(Exit(exit_code:))
    }
    "port_opened" -> {
      use port <- decode.field("port", decode.int)
      use address <- decode.field("address", decode.string)
      use pid <- decode.field("pid", decode.int)
      decode.success(PortOpened(port:, address:, pid:))
    }
    "port_closed" -> {
      use port <- decode.field("port", decode.int)
      use address <- decode.field("address", decode.string)
      use pid <- decode.field("pid", decode.int)
      decode.success(PortClosed(port:, address:, pid:))
    }
    _ -> decode.failure(Exit(1), "ControlFrame")
  }
}

pub fn run(
  subj: Subject(#(Int, BitArray)),
  cmd: List(String),
  sprite_name: String,
  dir: String,
  sprite_credentials: pixel.SpriteCredentials,
) {
  let url =
    "https://api.sprites.dev/v1/sprites/" <> sprite_name <> "/exec"

  io.println("[execute_command] connecting to: " <> url <> " dir=" <> dir)

  let assert Ok(base) = request.to(url)

  let cmd_query =
    cmd
    |> list.map(fn(i) { #("cmd", i) })

  let query = [#("tty", "false"), #("dir", dir), ..cmd_query]

  let req =
    base
    |> request.set_query(query)
    |> request.set_header(
      "authorization",
      "Bearer " <> sprite_credentials.token,
    )

  case
    stratus.new(req, Nil)
    |> stratus.on_message(handle_message(subj))
    |> stratus.on_close(handle_close)
    |> stratus.start
  {
    Ok(_started) -> {
      io.println("[execute_command] stratus started OK")
      Ok(Nil)
    }
    Error(e) -> {
      io.println("[execute_command] stratus failed to start: " <> string.inspect(e))
      Error(e)
    }
  }
}

fn handle_close(_state: State, _reason: stratus.CloseReason) -> State {
  io.println("[execute_command] ws closed")
  Nil
}

fn handle_message(session_subj: Subject(#(Int, BitArray))) {
  fn(state, msg, _conn) {
    case msg {
      stratus.Text(msg) -> {
        io.println("[execute_command] text frame: " <> msg)
        handle_text_message(state, msg)
      }
      stratus.Binary(<<1, payload:bits>>) -> {
        io.println("[execute_command] stdout frame")
        process.send(session_subj, #(1, payload))
        stratus.continue(state)
      }
      stratus.Binary(<<2, payload:bits>>) -> {
        io.println("[execute_command] stderr frame")
        process.send(session_subj, #(2, payload))
        stratus.continue(state)
      }
      stratus.Binary(<<3, code:8, _rest:bits>>) -> {
        io.println("[execute_command] exit frame code=" <> int.to_string(code))
        process.send(session_subj, #(3, <<code>>))
        stratus.stop()
      }
      stratus.Binary(_other) -> {
        io.println("[execute_command] unknown binary frame")
        stratus.continue(state)
      }
      stratus.User(_) -> stratus.continue(state)
    }
  }
}

fn handle_text_message(state: State, msg: String) {
  let maybe_decoded = json.parse(msg, control_frame_decoder())

  case maybe_decoded {
    Ok(Debug(msg: _msg, pid: _pid, t_ms: _t_ms)) -> stratus.continue(state)
    Ok(Resize(cols: _cols, rows: _rows)) -> stratus.continue(state)
    Ok(SessionInfo(
      session_id: _session_id,
      command: _command,
      created: _created,
      cols: _cols,
      rows: _rows,
      is_owner: _is_owner,
      tty: _tty,
    )) -> {
      stratus.continue(state)
    }
    Ok(Exit(exit_code: _exit_code)) -> stratus.stop()

    Ok(PortOpened(port: _port, address: _address, pid: _pid)) ->
      stratus.continue(state)

    Ok(PortClosed(port: _port, address: _address, pid: _pid)) ->
      stratus.continue(state)
    Error(_) -> stratus.stop()
  }
}
// pub fn main() {
//   let subj = process.new_subject()
//   let _ws_subj = make_request(subj)

//   stream_loop(subj)
// }

// fn stream_loop(subj: Subject(#(Int, BitArray))) -> Nil {
//   case process.receive_forever(subj) {
//     #(1, payload) -> {
//       io.print(payload |> bit_array.to_string |> result.unwrap(""))
//       stream_loop(subj)
//     }
//     #(2, payload) -> {
//       io.print(payload |> bit_array.to_string |> result.unwrap(""))
//       stream_loop(subj)
//     }
//     #(3, <<code, _rest:bits>>) -> {
//       io.println("\n[exit] code " <> int.to_string(code))
//       Nil
//     }
//     _other -> stream_loop(subj)
//   }
// }
