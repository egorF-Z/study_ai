# StudyAI — Xcode Project Setup Guide

All Swift source files are ready. Follow these steps to create the Xcode project and link them.

---

## 1. Create a New Xcode Project

1. Open Xcode → **File > New > Project**
2. Choose **iOS → App**
3. Fill in:
   | Field | Value |
   |---|---|
   | Product Name | StudyAI |
   | Bundle Identifier | com.studyai.app |
   | Interface | SwiftUI |
   | Storage | SwiftData |
   | Language | Swift |
4. **Save the project to this folder** (`~/Desktop/StudyAI/`) so Xcode places its `.xcodeproj` alongside the existing source files.

---

## 2. Delete Xcode's auto-generated files

Xcode generates `ContentView.swift` and your app entry file. Delete them (move to trash) — we have our own.

---

## 3. Add Source Files to the Project

In Xcode's Project Navigator, right-click the `StudyAI` group and choose **Add Files to "StudyAI"…**

Add **all** `.swift` files, preserving their folder structure:

```
StudyAIApp.swift
ContentView.swift
Models/
  StudyAIModels.swift
Services/
  AIService.swift
Views/
  ScanView.swift
  ExplainView.swift
  ExamView.swift
  PlanView.swift
  PaywallView.swift
  Components/
    ToastView.swift
    LoadingShimmerView.swift
    EmptyStateView.swift
Utils/
  DesignSystem.swift
  HapticManager.swift
  PaywallManager.swift
  StringExtensions.swift
```

Check **"Create groups"** (not folder references) and make sure your target is checked.

---

## 4. Add the StoreKit Configuration

1. Drag `StudyAI.storekit` into the project navigator.
2. Go to **Product > Scheme > Edit Scheme > Run > Options**.
3. Set **StoreKit Configuration** to `StudyAI.storekit`.

---

## 5. Configure Info.plist

Add these keys to your `Info.plist` (or the project's Info tab):

| Key | Value |
|---|---|
| `NSCameraUsageDescription` | StudyAI needs camera access to scan study documents. |
| `NSPhotoLibraryUsageDescription` | StudyAI needs photo library access to import images. |

---

## 6. Set Deployment Target

In **Project Settings > General > Minimum Deployments**, set iOS to **17.0**.

---

## 7. Add Gemini API Key

Open `Services/AIService.swift` and replace the placeholder:

```swift
private let apiKey = "PASTE_YOUR_KEY_HERE"
```

with your real Gemini API key from [Google AI Studio](https://aistudio.google.com/app/apikey).

---

## 8. Build & Run

Select an **iOS 17+ Simulator** and press **⌘R**.

---

## Architecture

```
StudyAIApp.swift        — @main, ModelContainer setup
ContentView.swift       — TabView (4 tabs)
Models/                 — SwiftData @Model classes + transient structs
Services/AIService.swift — Gemini REST API (complete + stream)
Views/ScanView.swift    — VisionKit OCR → AI Flashcards → Swipeable deck
Views/ExplainView.swift — Streaming AI explanation with history
Views/ExamView.swift    — AI exam generator with 3 question types
Views/PlanView.swift    — AI study schedule with timeline + checkboxes
Views/PaywallView.swift — StoreKit 2 subscription paywall
Utils/                  — DesignSystem, HapticManager, PaywallManager
```

## Free Tier Logic

- Users get **10 free AI calls** tracked in `UserDefaults`.
- On the 11th call, `AIService` throws `PaywallError`, triggering the paywall sheet.
- After a successful StoreKit purchase, `isPro = true` is stored and calls are unlimited.

## Design System

| Token | Value |
|---|---|
| Background | `#0A0F1E` (deep navy) |
| Accent | `#6C63FF` |
| Card | `#131929` |
| Corner radius | 16pt |
| Font headings | SF Pro Display |
