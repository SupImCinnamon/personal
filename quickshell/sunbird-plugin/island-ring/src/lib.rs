//! Tells the dynamic island which calls are ringing you.
//!
//! Discord's RPC has no ring event, so this watches the gateway's CALL_* events
//! (read-only: it changes nothing Discord sees) and posts every ringing call
//! with the users it rings to the island bridge on loopback
//! (scripts/discord_island_bridge.py). The bridge picks the ones ringing you,
//! names them, and answers them.

use std::cell::RefCell;

use sunbird::plugin::{
   gateway::{
      Filter,
      Payload,
      Subscription,
      subscribe,
   },
   host::now,
   http::{
      Method,
      Request,
      fetch,
   },
   log::{
      Level,
      write,
   },
};
use sunbird_sdk::Event;

const BRIDGE: &str = "http://127.0.0.1:47811/ring";
/// Shared with the bridge, so no other local program can post fake rings.
const TOKEN: &str = include_str!(concat!(env!("HOME"), "/.local/state/quickshell/discord-island-token"));
const CALL_EVENTS: [&str; 3] = ["CALL_CREATE", "CALL_UPDATE", "CALL_DELETE"];

#[derive(Default)]
struct State {
   hooks:   Vec<Subscription>,
   /// Calls ringing anyone, oldest first: (channel, users being rung). Every
   /// signed-in account's client reaches this plugin, so which user is "you" is
   /// left to the bridge, which knows it from RPC.
   calls:   Vec<(u64, Vec<u64>)>,
   /// Orders the posts: the bridge drops one older than the last it took.
   seq:     u64,
   /// Whether the last post got through, to log only changes.
   reached: Option<bool>,
}

thread_local! {
   static STATE: RefCell<State> = RefCell::default();
}

/// Posts every ringing call, so a lost post is fixed by the next one:
/// `{"seq": n, "calls": {"<channel>": ["<user>", ...], ...}}`.
async fn post() {
   let (body, seq) = STATE.with_borrow_mut(|state| {
      state.seq = state.seq.max(now().saturating_mul(1000)) + 1;
      let calls: Vec<String> = state
         .calls
         .iter()
         .map(|(channel, users)| {
            let users: Vec<String> = users.iter().map(|id| format!("\"{id}\"")).collect();
            format!("\"{channel}\":[{}]", users.join(","))
         })
         .collect();
      (format!("{{\"seq\":{},\"calls\":{{{}}}}}", state.seq, calls.join(",")), state.seq)
   });
   let result = fetch(Request {
      method:  Method::Post,
      url:     BRIDGE.to_owned(),
      headers: vec![
         ("Content-Type".to_owned(), "application/json".to_owned()),
         ("X-Island-Token".to_owned(), TOKEN.trim().to_owned()),
      ],
      body:    Some(body.into_bytes()),
   })
   .await;
   let reached = matches!(&result, Ok(response) if response.status / 100 == 2);
   let changed = STATE.with_borrow_mut(|state| state.reached.replace(reached) != Some(reached));
   if changed || !reached {
      let text = match &result {
         Ok(response) if reached => format!("island bridge reachable (post {seq})"),
         Ok(response) => format!("island bridge answered HTTP {}", response.status),
         Err(err) => format!("island bridge unreachable: {err:?}"),
      };
      write(if reached { Level::Info } else { Level::Warn }, &text);
   }
}

struct IslandRing;

#[sunbird_sdk::plugin(
   platform: "desktop",
   grants: [gateway, http],
   description: "Shows incoming Discord calls in the Quickshell dynamic island",
   version: "0.1.0",
   author: "cinnamon",
)]
impl Plugin for IslandRing {
   async fn init() -> Result<(), String> {
      let all = Filter {
         channel: None,
         guild:   None,
         author:  None,
      };
      let mut hooks = vec![subscribe(0, Event::Ready.name(), all).map_err(|err| format!("READY: {err:?}"))?];
      for event in CALL_EVENTS {
         match subscribe(0, event, all) {
            Ok(hook) => hooks.push(hook),
            Err(err) => write(Level::Error, &format!("can't watch {event}: {err:?}")),
         }
      }
      STATE.with_borrow_mut(|state| state.hooks = hooks);
      // Clears anything a previous run left, and shows in the log whether the bridge is reachable.
      post().await;
      Ok(())
   }

   async fn gateway_event(_tag: u32, payload: &Payload) {
      let event = payload.event();
      let json = payload.json();
      let changed = STATE.with_borrow_mut(|state| {
         if event == Event::Ready.name() {
            let had = !state.calls.is_empty();
            state.calls.clear();
            return had;
         }
         let Some(channel) = payload
            .channel()
            .or_else(|| json.get("channel_id").and_then(|id| id.unsigned()))
         else {
            return false;
         };
         let ringing: Vec<u64> = if event == "CALL_DELETE" {
            Vec::new()
         } else {
            json.get("ringing")
               .map(|ringing| ringing.items().iter().filter_map(|user| user.unsigned()).collect())
               .unwrap_or_default()
         };
         let old = state.calls.iter().position(|(id, _)| *id == channel);
         match (old, ringing.is_empty()) {
            (Some(i), true) => {
               state.calls.remove(i);
               true
            },
            (Some(i), false) if state.calls[i].1 != ringing => {
               state.calls[i].1 = ringing;
               true
            },
            (None, false) => {
               state.calls.push((channel, ringing));
               true
            },
            _ => false,
         }
      });
      if changed {
         let count = STATE.with_borrow(|state| state.calls.len());
         write(Level::Info, &format!("{event}: {count} ringing call(s)"));
         post().await;
      }
   }
}
