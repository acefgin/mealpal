
# 🧪 Test Plan & QA Scripts — Smart Pantry & Meal Planner (MVP)

## Scope
Covers unit, integration, and UI acceptance tests for inventory, recipes/meal plan, grocery diff, realtime sync, and notifications/widgets.

---

## 1. Unit Tests

### 1.1 Units Conversion
- **Given** oz → g, tsp/tbsp → ml
- **Then** values convert within ±0.5% tolerance

### 1.2 Grocery Diff
- Inputs: ingredients [{name:'Chicken',400g}, {'Spinach',150g}] and inventory lots [{'Chicken',200g}, {'Spinach',100g (expires sooner)}]
- **Expect** needed: Chicken=200g, Spinach=50g (lots consumed FIFO by expiry)

### 1.3 Package Rounding
- Needed 0.7 L milk, package=1.0 L → **Expect** shopping list shows 1 carton

### 1.4 Receipt Alias Mapping (Phase 2)
- "CHKN BRST" at Costco → "Chicken Breast"
- **Expect** canonical item mapping and confirmation required

### 1.5 RLS Smoke
- With JWT of user A in household A, selecting items from household B **fails**

---

## 2. Integration Tests

### 2.1 Supabase Sync
- Seed household, add item on device A, sync
- Device B subscribes to realtime changes
- **Expect** item appears on B after A marks purchased → inventory incremented

### 2.2 Conflict Resolution (Quantities)
- A increments list item qty +1
- B decrements same item -1
- **Expect** server-wins with last-writer; app merges deltas safely or prompts

### 2.3 Storage Signed URLs
- Upload receipt image; generate signed URL; expire
- **Expect** access denied after expiry

---

## 3. UI Tests (XCTest)

### 3.1 First Run
- Launch → onboarding → Apple Sign In (mock) → create household
- **Expect** lands on Home with empty states visible

### 3.2 Barcode → Add to Pantry
- Tap Scan → inject mock barcode "0123456789"
- If known item → confirm qty & location → **Expect** inventory list shows item
- If unknown → create item flow → **Expect** item template saved

### 3.3 Meal Plan → Grocery List
- Add 3 recipes with ingredients
- Generate list → **Expect** quantities correct (after unit conversion)
- Mark items purchased → **Expect** pantry updated

### 3.4 Realtime
- Two simulators join same household
- Change list item status to "in_cart" on A → **Expect** B updates within 2s

### 3.5 Notifications (Local)
- Seed item expiring in 1 day
- Trigger background task → **Expect** local notification "Use soon" appears

### 3.6 Widgets
- Add widget to home screen
- **Expect** shows today’s meal and expiring count; tapping opens correct screen

---

## 4. Manual QA Checklist

- [ ] VoiceOver reads primary actions
- [ ] Dynamic Type scales up to XL without clipping
- [ ] Offline mode: add items, then reconnect → sync resolves
- [ ] Dark mode visuals sane
- [ ] Network error banners actionable (Retry)
- [ ] Deleting a household removes dependent rows (cascade)
- [ ] Data export & delete account flows available

---

## 5. Test Data & Fixtures

- `fixtures/items.json`: common pantry items
- `fixtures/recipes.json`: 5 dinner recipes
- `fixtures/barcodes.json`: known UPC→item mappings
- `fixtures/receipts/` images & parsed JSON

---

## 6. Tooling

- **Unit/UI**: XCTest
- **Snapshots**: iPhone 13/15/Pro Max baselines
- **Lint**: SwiftFormat + SwiftLint (optional)
- **CI**: Fastlane lanes `test`, `beta`

---

## 7. Exit Criteria

- All critical paths green
- Crash-free sessions > 99% on TestFlight
- Realtime lag p50 < 2s for list updates
- DoD from EndGoal.md satisfied
