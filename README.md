# Keyline

> View Illustrator and Photoshop files on a Mac without Adobe, and export to open formats.

<p align="center">
  <img src="docs/images/hero.png" width="800" alt="Keyline showing an Illustrator file, the drop zone, and a Photoshop file with its layer tree">
</p>

## What it does

A native macOS viewer for Adobe Illustrator and Adobe Photoshop files. It does not edit them. It shows them the way those apps would on screen, then lets you print or export to open formats.

## What it opens

| Extension | How Keyline reads it |
| --- | --- |
| `.ai`, `.ait` | PDF stream inside the file (Illustrator’s default “Create PDF Compatible File”) via PDFKit. Artboards become pages. |
| `.eps`, `.epsf` | Embedded PDF if present, otherwise the TIFF preview stored in a binary EPS header. |
| `.psd`, `.psb` | Flattened composite via Image I/O (color-managed, what Photoshop saved as the merged preview) plus a parsed layer tree and per-layer pixels when they are 8/16/32-bit RGB, gray, or CMYK. |
| `.pdf` | Opened as a document, useful for files already exported from Illustrator. |

Older Illustrator files saved **without** PDF compatibility are a private PostScript format. macOS no longer includes a PostScript interpreter, so Keyline cannot reconstruct those files. Re-save them from Illustrator with PDF compatibility on.

Photoshop adjustment layers, smart objects, and layer styles still appear in the layer list. Their *appearance* is in the composite; isolated pixels may be empty, which matches how the PSD format stores those layer types.

## Usage example

Drag `Samples/Layers.psd` onto Keyline to browse layers, then File > Export > OpenRaster to open the layers in Krita or GIMP.

## Export and print

- **PDF** — For Illustrator this is the embedded vector PDF, not a rasterization. For Photoshop it is a one-page PDF of the composite.
- **PNG / JPEG / TIFF** — Raster export at 1×–4×.
- **OpenRaster (`.ora`)** — Open layered raster (Krita, GIMP, MyPaint). Each decoded Photoshop layer becomes a PNG sheet inside a ZIP, with `stack.xml` preserving names, opacity, visibility, and groups.
- **Print…** — Standard macOS print panel, including **Save as PDF**.

PDF is the right open interchange format for Illustrator artwork. OpenRaster is the right open interchange format for layered Photoshop documents.

Opening and viewing every supported file stays free. **Export** (every format above) requires a **Keyline Pro** subscription. Print stays on the free tier. There is no batch export in this release; if it is added later, it uses the same Pro gate.

## Keyline Pro

StoreKit 2 auto-renewable subscription in one group, **Keyline Pro**:

| Product | Placeholder ID |
| --- | --- |
| Monthly | `com.nightmoose.keyline.pro.monthly` |
| Yearly | `com.nightmoose.keyline.pro.yearly` |

A free user who chooses File > Export, Export PDF, or the toolbar Export control sees a paywall sheet with Subscribe, **Restore Purchases**, and **Manage Subscription**. The Keyline Pro menu exposes the same actions.

Entitlement comes from `Transaction.currentEntitlements` and `Transaction.updates`. Access is granted from this Apple Account’s own verified, unrevoked, unexpired transaction, including:

- **purchased** — individual subscriber or Group Purchases purchaser
- **familyShared** — Family Sharing beneficiary of the purchaser’s seat
- **assigned** — invited Group Purchases member (Apple-hosted invitations) or an organization-assigned seat

The app does not invent a second product for teams. Group Purchases uses the same product IDs with `Product.PurchaseOption.seats(_:)`. A group can have up to 100 seats. Seat-based pricing terms (`supportsMultiSeatPurchase` and `pricingTerms`) need **Xcode 27.3** and the **macOS 27.3 SDK**.

Local StoreKit testing uses `Configuration/Keyline.storekit` (wired on the Keyline scheme). Prices in that file are placeholders; live prices are set in App Store Connect.

The App Sandbox is unchanged (`com.apple.security.app-sandbox` plus user-selected file read/write).

## Requirements

- macOS 14 or later (seat pricing UI and invitation sheets: macOS 27.3 or later)
- Xcode 15 or later to build viewing and individual subscribe
- **Xcode 27.3** (macOS 27.3 SDK) to compile Group Purchases merchandising (`supportsMultiSeatPurchase`, seat `pricingTerms`, group-scoped Manage Subscription)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)

## Quickstart

```bash
brew install xcodegen
git clone https://github.com/nightmoose/Keyline.git
cd Keyline
xcodegen generate
open Keyline.xcodeproj    # Run (Cmd-R), then open an .ai or .psd
```

## Build

```bash
xcodegen generate
open Keyline.xcodeproj
```

Signing: choose your own team in Xcode. The bundle id is `com.nightmoose.keyline`; change it in `project.yml` if you sign under a different team. Keep the `com.nightmoose.keyline.pro.*` product IDs in sync with that prefix.

Or from the command line:

```bash
xcodegen generate
xcodebuild -scheme Keyline -configuration Debug -derivedDataPath build
```

The Debug app lands at `build/Build/Products/Debug/Keyline.app`.

## Tests

```bash
xcodebuild -scheme Keyline -configuration Debug -derivedDataPath build test
```

The suite writes a small layered PSD and a PDF-wrapped `.ai` in memory, then checks parsing, layer names, and OpenRaster export. Additional tests cover Pro entitlement and export gating (including Family Sharing and assigned Group Purchases seats) without calling the App Store.

Demo files (a two-artboard `.ai` and a three-layer `.psd`) can be generated with:

```bash
swift scripts/generate-samples.swift .
open build/Build/Products/Debug/Keyline.app Samples/Layers.psd Samples/Artboards.ai
```

## Project layout

```
Sources/App          Document types and menus
Sources/Models       Artwork, PSD, and Illustrator models
Sources/Services     PDF extraction, PSD parser, export, ZIP, StoreKit 2
Sources/Views        Welcome, canvas, layers, inspector, paywall
Configuration        Local StoreKit configuration for Xcode testing
Tests                PackBits, loaders, round-trip fixtures, Pro gating
```

## App Store Connect checklist

Alex must do this in App Store Connect before the paid build can sell. The app does not set prices.

1. Open **Keyline Viewer** → **Subscriptions** and create the subscription group **Keyline Pro**.
2. Add two auto-renewable subscriptions with IDs `com.nightmoose.keyline.pro.monthly` (1 month) and `com.nightmoose.keyline.pro.yearly` (1 year). Reference names can match the local StoreKit file.
3. Set the **price** for each product (per-seat list price). Optionally add up to five volume-discount tiers.
4. Under **Purchase Options**, turn on **multiseat / Group Purchases** (customers can buy multiple seats). New StoreKit 2 subscriptions default to this unless Family Sharing was already on; confirm it is **Yes**.
5. Choose where the subscription can be bought: App Store, and Apple Business / Apple School Manager if you want organization volume seats.
6. Turn on **Family Sharing** if you want it. If both Family Sharing and Group Purchases are on, only the group purchaser’s seat is family-shareable; other seats are individual.
7. Prefer **Apple-hosted invitations** unless you will host invitations on your own server (this app grants access from StoreKit transactions, which matches Apple-hosted invitations).
8. Submit the binary that includes this StoreKit 2 paywall with the in-app purchases attached to the version.

Local testing does not replace that setup. Use `Configuration/Keyline.storekit` in Xcode (scheme → Run → Options → StoreKit Configuration) until the products exist in App Store Connect.

## License

[MIT](./LICENSE) © 2026 NightMoose, Inc.

Keyline is an independent project and is not affiliated with or endorsed by Adobe. Adobe, Illustrator and Photoshop are trademarks of Adobe Inc.
