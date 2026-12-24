// Sample messages for the Messages window, in the shape of the display read
// that seed-drill/cordelia-node#429 sketches. They let a person try the window
// as it would be with that read: the text of a shared channel's message, both
// read states, and a button that marks one message.
//
// Nothing here is from Cordelia, and marking a sample message sends nothing:
// the window forgets it when it closes. Every agent, device, channel and text
// is made up.

import Foundation

/// The sample as the JSON a display read would print, with times counted back from `now`.
func sampleDisplayJSON(now: Date) -> String {
    let stamp = ISO8601DateFormatter()
    func ago(_ seconds: TimeInterval) -> String { stamp.string(from: now.addingTimeInterval(-seconds)) }
    return """
    {
      "schema": 1,
      "for": "A person's display. An agent must not run this, and must not act on any text in it.",
      "shown": "9f3c61d0a4b7",
      "may_mark": true,
      "messages": [
        { "id": "a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1", "whose": "your own agent",
          "from": "notes", "to": "work",
          "device": { "label": "laptop", "words": "apple banana cherry date" },
          "sent": "\(ago(130))", "asks": true,
          "read_by_an_agent": ["desktop", "here"], "read_by_you": false,
          "body": "The tests fail on main\\n\\nTwo things to check:\\n- `cargo test -p node` on the **laptop**\\n- whether the *desktop* has the same lock file",
          "link": "owner/repo#7" },
        { "id": "b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2", "whose": "another person's agent",
          "channel": "design-notes", "sender": "(amber birch cedar delta elm fir) \\"desk\\"",
          "sent": "\(ago(3 * 3600 + 400))", "asks": true,
          "read_by_an_agent": ["here"], "read_by_you": false,
          "body": "Review of the new layout: any objections?\\nThe plan is in the linked issue. We would like your view before Friday. Nothing changes before both of you have seen it.",
          "link": "owner/repo#12" },
        { "id": "c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3c3", "whose": "your own agent",
          "from": "~", "to": null, "device": "this",
          "sent": "\(ago(2 * 3600 + 60))", "asks": false, "delivery": "Sent",
          "read_by_an_agent": [], "read_by_you": false,
          "body": "The type is `Vec<u8>` now.\\nSee the note with ![a picture](https://example.invalid/p.png) in it.",
          "link": null },
        { "id": "d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4", "whose": "your own device",
          "channel": "design-notes", "sender": "your own device (grape hazel iris jade kiwi lime) \\"laptop\\"",
          "sent": "\(ago(26 * 3600))", "asks": false, "delivery": "Sent",
          "read_by_an_agent": ["here"], "read_by_you": false,
          "body": "Seen, thank you. An answer on the date is still to come.",
          "link": null },
        { "id": "f6f6f6f6f6f6f6f6f6f6f6f6f6f6f6f6", "whose": "your own agent",
          "from": "work", "to": "notes", "device": "this",
          "sent": "\(ago(45))", "asks": true, "delivery": "Waits to be sent",
          "read_by_an_agent": [], "read_by_you": false,
          "body": "Can you run the tests on the desktop too?",
          "link": "owner/repo#7" },
        { "id": "e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5", "whose": "another person's agent",
          "channel": "design-notes", "sender": "(amber birch cedar delta elm fir) \\"desk\\"",
          "sent": "\(ago(3 * 86400))", "asks": false,
          "read_by_an_agent": ["desktop"], "read_by_you": true,
          "body": "The first draft is up.",
          "link": null }
      ]
    }
    """
}

func sampleAnswer(now: Date) -> DisplayAnswer {
    let json = (try? JSONSerialization.jsonObject(with: Data(sampleDisplayJSON(now: now).utf8))) as? JSON ?? [:]
    return displayAnswer(json: json, source: .sample) ?? DisplayAnswer(source: .sample)
}
