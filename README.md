# Repair Desk — gadget repair job-ticket & device intake app

Device intake and job tickets for mobile-phone, laptop and electronics repair shops. At the
counter it records the device's IMEI or serial, the fault, the passcode or pattern and the
condition (with photos), gets the customer's signature, and then tracks the job from
estimate to approval to parts to ready to a signed hand-over. Offline, on one phone, no
account.

Explainer site: **<https://sreenivas-sadhu-prabhakara.github.io/gadget-repair-job-ticket-device-intake/>** ·
part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/) (catalog entry MSME-740).

## What it does

- **Signed device intake.** Customer name and phone, device type, brand and model,
  **IMEI checked against its Luhn check digit** (or serial number for laptops and dead
  phones), the fault in the customer's words, power state, ten common damage marks, notes,
  accessories received, and condition photos from the camera. The customer is told about
  data loss, ticks the box, and signs on screen. Only then is ticket `JT-0001` created, and
  the intake can no longer be edited.
- **Passcode or pattern, held briefly.** PIN, password, 3×3 unlock pattern, or "customer did
  not share it". Patterns are stored the way the phone records them (a line from dot 1 to
  dot 3 picks up dot 2). The passcode is hidden on screen, never appears on any receipt or
  message, and is **erased automatically** when the ticket closes — or earlier with one tap.
- **Estimate → approval → parts → ready.** Estimates and how the customer approved them
  (in person, call, WhatsApp, SMS). Raising an estimate above what was approved sends the
  ticket back for approval. The final charge can never exceed the approved amount, and an
  unrepaired device can be charged at most the inspection fee signed for at intake.
- **Payments.** Advances at intake, payments at any time, never more than is due once the
  charge is fixed; any advance above the final charge is refunded at hand-over.
- **Messages for the customer.** Intake receipt, estimate request, ready-for-pickup message
  with the **repair-warranty days and terms**, unclaimed reminder naming the disposal date,
  and delivery receipt — handed to WhatsApp, SMS or a printer through the share sheet.
- **Signed hand-over.** Balance settled and customer's signature required; the warranty end
  date is fixed and a later "it broke again" can be looked up by IMEI or serial.
- **Unclaimed devices and the e-waste register.** Ready devices past your limit show as
  unclaimed. A ticket can be closed as unclaimed only after your disposal period *and* the
  number of pickup notices you set; it then goes on an e-waste register alongside replaced
  parts, where you record hand-overs to a recycler with their registration number.
- **Search and export.** Find any ticket by number, name, phone, IMEI or serial. CSV export
  of the job register and the e-waste register.

## Who it's for

Mobile-phone, laptop and electronics repair counters in India and the Philippines — one or
two people at a counter with a queue, using a paper slip or a notebook today, and losing
arguments at pickup about scratches, prices and data.

## The named rules it implements

| Rule | Where | What the app does |
| --- | --- | --- |
| E-Waste (Management) Rules, 2022 (India) | `domain/book.dart` (`EwasteItem`, `disposeTicket`, `handOverEwaste`) | Register of abandoned devices and replaced parts held for recycling, and of each hand-over (to whom, their registration number as given, date). Does not verify registrations or decide your role under the rules — **check current rules**. |
| RA 6969 (Toxic Substances and Hazardous and Nuclear Wastes Control Act, 1990) and DENR hazardous-waste rules (Philippines) | same register | Same record-keeping for handing e-waste to an accredited channel — **check current rules**. |
| IMEI check digit (Luhn algorithm) | `domain/imei.dart` | 15-digit IMEI must pass its check digit; 16-digit IMEISV accepted without one. |
| Android unlock-pattern geometry | `domain/lock.dart` | At least 4 dots, no repeats, crossed dots added in the phone's order. |
| Your shop policy (not law) | `domain/book.dart` `ShopSettings` | Warranty days and terms (default 30), unclaimed after (30), disposal after (90) and notices before disposal (2), intake terms. All editable; the defaults are suggestions, not legal figures. |

## Install and run

Flutter 3.44 or newer (Dart 3.12).

```sh
flutter pub get
flutter run                  # on a connected phone or emulator
flutter test                 # unit tests of every rule + widget tests of the intake gate
flutter analyze
flutter build apk --release  # Android
flutter build ios --release  # iOS, on a Mac with Xcode
```

### How the code is laid out

```
lib/
  domain/   pure Dart, every rule, no Flutter imports (a test enforces this)
    money.dart      integer paise/centavos, ₹ lakh grouping, ₱ western grouping
    imei.dart       Luhn check, IMEISV
    lock.dart       lock kinds, pattern normalisation, secret erasure
    ticket.dart     intake, ticket, signature, payments, history, JSON
    workflow.dart   intake form checks and every status move with its money rule
    book.dart       shop settings, numbering, lists, search, warranty lookup, e-waste register
    messages.dart   receipt and customer message wording
    export.dart     CSV (formula-injection safe)
  data/     shared_preferences store, camera/photo folder
  ui/       screens: home, intake, ticket, settings, e-waste
test/       unit tests per domain file + widget tests
docs/       the explainer site published with GitHub Pages
```

Amounts are integer **minor units** everywhere — never floating point.

### Dependencies, and why each one is here

| Dependency | Why |
| --- | --- |
| `shared_preferences` | Smallest well-known local store on both platforms; the book is one JSON document. |
| `share_plus` | Hands receipts, messages and CSVs to the shop's own WhatsApp/SMS/printer. The app cannot send anything itself. |
| `image_picker` | The only way to reach the camera for condition photos. |
| `path_provider` | The app's own documents folder, so photos outlive the camera's temporary cache. |
| `flutter_lints` | Lint rules, development only. |

## Scope and accuracy — what it does NOT do

- **No cloud sync, no backup, no multi-counter.** The book lives on one phone; if it is lost
  or wiped, the tickets go with it. Photos are not included in the CSV export. Export
  regularly.
- **No IMEI blacklist or stolen-device check** (for example India's CEIR). The check digit
  catches typing mistakes, not stolen phones.
- **No legal decision on abandoned devices.** The disposal period and notice count are your
  written policy. Whether you may dispose of an uncollected device, and how long you must
  wait, depends on local law — check it before closing a ticket as unclaimed.
- **Does not verify recyclers.** The registration number is recorded as given.
- **Never sends a message.** No SMS permission, no network calls; every message goes out
  through your own apps under your own name.
- **Warranty days and terms are yours.** The app suggests 30 days; it does not know any
  statutory warranty period and does not claim one.
- **A finger signature is an acknowledgement record.** Whether it carries legal weight in a
  dispute is outside what this app can promise.
- **Not in scope:** GST/VAT invoicing, parts inventory, technician assignment, multiple
  shops, scheduled reminders, languages other than English for the interface and messages.

Decisions made while building (catalog entry left these open):

- "Sends a ready-for-pickup SMS/WhatsApp" is implemented as a prepared message handed to the
  share sheet, not an automatic send — the Open MSME brief forbids outbound network calls,
  and sending under the shop's own number keeps the shop in control.
- The passcode is kept until the ticket closes (the technician may need it at the end to
  test) and erased then; it can be erased earlier by hand.
- Approval channel is recorded but the approval message itself is not stored.

MIT licensed. Part of Open MSME — open-source tools for micro and small businesses in India
and the Philippines.
