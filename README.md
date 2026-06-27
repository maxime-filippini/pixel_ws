# pixel_ws

Client for websocket endpoints of the Sprites API. Sibling package to `pixel`.

## Why a separate package?

`pixel` is built using the "sans-IO" approach, and as such, it is available for
both the Javascript and Erlang targets.

For the time being, my understanding is that websocket handling needs to be more
opinionated. This library is Erlang-only, and provides actors that will handle
the websocket messages provided by the Sprites API, and send messages to 
provided subjects.