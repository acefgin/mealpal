
# 🎯 End Goal / MVP Guardrails — Smart Pantry & Meal Planner App

This file anchors the **core purpose**, **non‑negotiable requirements**, and **MVP boundaries** so agentic coding tools stay aligned.

---

## 📌 Vision Statement

A **modern iOS household kitchen assistant** that eliminates meal stress, prevents food waste, and automates grocery planning with minimal user effort.

---

## 🧭 Core Outcomes

- ✅ Weekly meal planning is **fast and delightful**
- ✅ Pantry/fridge inventory stays **accurate with low effort**
- ✅ Grocery list is **auto‑generated intelligently**
- ✅ Household stays **in sync in real‑time**
- ✅ User never runs out of essentials or forgets to use food before it expires

---

## 💎 Core MVP Features (required)

| Feature | Definition of Done |
|---|---|
Inventory system | Add/edit/expire food with barcode scan + manual add
Meal planning | Select recipes for 7 days + servings
Grocery auto‑list | Recipe ingredients − inventory = needed items
Barcode scan | Works via `DataScannerViewController` for UPC/EAN
Basic receipt OCR | Extract line items to inventory (Phase 2 if needed)
Real‑time sync | Shared grocery list instantly reflects changes
SwiftData offline | App works offline + syncs when online
Expired food alerts | Background reminders for upcoming expirations
Widget | Today's meals + add‑to‑list actions
App Intents | Siri shortcut: "Add milk to grocery list"

---

## 🚫 Anti‑Goals (explicit constraints)

| Not needed for MVP | Why |
|---|---|
Nutrition database | Scope creep; later add if user demand
AI grocery agent | Basic deterministic diff first
Full OCR product catalog | Start with alias mapping + confirm UI
Multi‑platform (Android/web) | Future; iOS first
Full collaborative cooking planner | Avoid bloat in v1

---

## 🎨 UX Principles (agent guardrails)

- Zero food waste. Zero stress.
- 3 taps or less for core actions.
- Prefer automation over data entry.
- Show, don’t ask → propose defaults and confirm.
- Keep UI clean and family‑friendly.
- Happy path first → manual fallback allowed.

---

## 🛠️ Technical Guardrails

**Architecture**
- SwiftUI + MVVM
- SwiftData offline storage
- Supabase sync (delta‑sync + realtime events)
- VisionKit scanning only (no external ML for MVP)

**Error Handling**
- Fail gracefully; queue offline operations
- Never lose user data

**Security**
- Strict RLS by household ID
- Private receipts bucket
- Sign in with Apple preferred

---

## 🎁 Success Criteria

User should be able to:

1. Scan milk → add to fridge.
2. Enter/Import 5 recipes.
3. Plan meals for week.
4. Auto‑generate grocery list.
5. Check off items while shopping.
6. Inventory updates automatically as items purchased.

And:

- Setup time < 5 minutes
- Grocery list updates instantly across devices
- Expiring food alerts reduce waste

---

## 🚀 North Star Metric

**% of meals cooked from planned ingredients + % expiring items rescued**

> If the app reduces stress + saves food + saves money → the MVP wins.

---

## ✅ Final statement

> **Build the smallest system that makes weekly meals effortless and food waste rare.**

If a decision conflicts:
- Choose **simplicity**
- Favor **effortless input**
- Protect **core UX over feature count**
