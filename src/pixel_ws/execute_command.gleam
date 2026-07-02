import gleam/dynamic/decode
import gleam/erlang/process.{type Subject}
import gleam/http/request
import gleam/json
import gleam/list
import gleam/otp/actor

import pixel
import pixel_ws/non_negative_int.{type NonNegativeInt}
import stratus

pub type State =
  Nil

pub type Event {
  Stdout(BitArray)
  Stderr(BitArray)
  Exited(Int)
}

pub type Command {
  Stop
}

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

pub fn decode_control_frame(
  msg: String,
) -> Result(ControlFrame, json.DecodeError) {
  json.parse(msg, control_frame_decoder())
}

pub fn run_cmd(
  subj: Subject(Event),
  cmd: List(String),
  sprite_name: String,
  dir: String,
  sprite_credentials: pixel.SpriteCredentials,
) -> Result(
  actor.Started(Subject(stratus.InternalMessage(Command))),
  actor.StartError,
) {
  let url = "https://api.sprites.dev/v1/sprites/" <> sprite_name <> "/exec"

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

  stratus.new(req, Nil)
  |> stratus.on_message(handle_message(subj))
  |> stratus.on_close(handle_close)
  |> stratus.start
}

pub fn stop(
  started: actor.Started(Subject(stratus.InternalMessage(Command))),
) -> Nil {
  process.send(started.data, stratus.to_user_message(Stop))
}

fn handle_close(_state: State, _reason: stratus.CloseReason) -> State {
  Nil
}

fn handle_message(session_subj: Subject(Event)) {
  fn(state, msg, _conn) {
    case msg {
      stratus.Text(msg) -> {
        handle_text_message(state, msg, session_subj)
      }
      stratus.Binary(<<1, payload:bits>>) -> {
        process.send(session_subj, Stdout(payload))
        stratus.continue(state)
      }
      stratus.Binary(<<2, payload:bits>>) -> {
        process.send(session_subj, Stderr(payload))
        stratus.continue(state)
      }
      stratus.Binary(<<3, code:8, _rest:bits>>) -> {
        process.send(session_subj, Exited(code))
        stratus.stop()
      }
      stratus.Binary(_other) -> {
        stratus.continue(state)
      }
      stratus.User(Stop) -> stratus.stop()
    }
  }
}

fn handle_text_message(state: State, msg: String, session_subj: Subject(Event)) {
  case decode_control_frame(msg) {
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
    Ok(Exit(exit_code: exit_code)) -> {
      process.send(session_subj, Exited(exit_code))
      stratus.stop()
    }

    Ok(PortOpened(port: _port, address: _address, pid: _pid)) ->
      stratus.continue(state)

    Ok(PortClosed(port: _port, address: _address, pid: _pid)) ->
      stratus.continue(state)
    Error(_) -> stratus.continue(state)
  }
}
