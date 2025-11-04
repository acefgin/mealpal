
# 🍽️ Smart Pantry & Meal Planner — Implementation Roadmap (MVP → v1.0)

**Goal:** Ship an iOS app that helps a household plan weekly meals, track pantry/fridge inventory, and auto-generate grocery lists by subtracting on‑hand items — with real‑time sync and minimal input friction (barcode + receipt OCR).  
**Platforms:** iOS 17+ (SwiftUI).  
**Data:** Supabase (Postgres + Auth + Realtime + Storage) with offline cache via SwiftData.  
**Target users:** Busy families / meal preppers.

---

## 0. TL;DR (You can paste this into vibe coding tools)

- **Tech stack:** SwiftUI · SwiftData · App Intents/Shortcuts · BackgroundTasks · VisionKit (OCR + barcode) · Supabase (Auth, Postgres, Realtime, Storage, RLS) · Fastlane/TestFlight.
- **MVP scope:** Recipes → Meal plan → Grocery list (diff vs pantry) → Purchase → Move to Pantry. Inventory via barcode scan & basic receipt OCR.
- **Security:** Row Level Security by `household_id`; all tables default‑deny.
- **Timeline:** 4 sprints (1 week each) for MVP; +2 sprints polish.

---

## 1. Product Slices & Acceptance Criteria

### 1.1 Inventory (Pantry/Fridge/Freezer)
- [ ] **Create/Update/Delete items** with name, unit, qty, location, expiration.
- [ ] **Barcode scan** → map to canonical item or create item template.
- [ ] **(Phase 2)** **Receipt OCR** → parse lines, map to items, add to inventory with optional expiry defaults.
- [ ] Batch add/consume (e.g., using a recipe).
**Done when:** User can add milk via barcode, edit qty, and see it listed by location & “expires soon”.

### 1.2 Recipes & Meal Planning
- [ ] CRUD recipes (name, steps, tags, ingredients with qty/unit).
- [ ] Plan 7 days (B/L/D) with servings.
**Done when:** User can pick 5+ recipes for a week and see daily plan cards.

### 1.3 Grocery List (Auto-generate)
- [ ] Generate “Needed” = sum(recipe ingredients) − available inventory (FIFO by expiry).
- [ ] Group by category/aisle; toggle store; allow substitutions.
- [ ] Mark purchased → write back to inventory.
**Done when:** List shows exact quantities; marking purchased increments pantry with sensible package rounding.

### 1.4 Sharing & Sync
- [ ] Household membership; invite via magic link.
- [ ] Real‑time list updates across members.
**Done when:** Two phones see list changes within a second or two.

### 1.5 Notifications & Widgets
- [ ] “Expiring in X days” local alerts (BackgroundTasks scheduler).
- [ ] Home/Lock screen widget: Today’s meals, items needed, quick add.
**Done when:** App surfaces a daily nudge at 9am and widget reflects current list.

### 1.6 Privacy & Security
- [ ] RLS enabled for all tables; storage bucket access scoped.
- [ ] Minimize stored PII from receipts; user can delete images.
**Done when:** External row access outside household is impossible with direct SQL attempts.

---

## 2. Architecture

### 2.1 High Level
- **Client:** SwiftUI → ViewModels (Observable) → **Data Layer** (Repository) → **Offline** (SwiftData) ↔ **Supabase**.
- **Sync:** Foreground/Background delta sync on modified timestamps; Supabase Realtime for shopping list.
- **Vision:** VisionKit `DataScannerViewController` for barcodes & OCR.
- **Units:** Deterministic unit map (tbsp↔ml, oz↔g) + simple packaging table for rounding.

### 2.2 Data Flow (Grocery Diff)
1. Fetch week’s recipes (+ servings) → expand ingredients to canonical units.
2. Compute available quantities by item (prefer lots that **expire sooner**).
3. Needed = max(0, Required − Available).
4. Round to nearest package size for list (e.g., 0.7 carton → 1 carton).

---

## 3. Supabase Setup

### 3.1 Schema (MVP)
```sql
-- users are managed by Supabase auth; we mirror minimal info if needed
create table households (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  created_at timestamptz default now()
);

create table household_members (
  household_id uuid references households(id) on delete cascade,
  user_id uuid not null, -- maps to auth.uid()
  role text check (role in ('owner','member')) default 'member',
  primary key (household_id, user_id)
);

create table items (
  id uuid primary key default gen_random_uuid(),
  household_id uuid references households(id) on delete cascade,
  barcode text, -- EAN/UPC; nullable
  name text not null,
  brand text,
  size numeric, -- e.g., 1.0
  unit text,    -- e.g., "L","g","piece"
  category text, -- "Dairy", "Produce", etc.
  shelf_life_days int, -- default expiry hint
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

create table inventory (
  id uuid primary key default gen_random_uuid(),
  household_id uuid references households(id) on delete cascade,
  item_id uuid references items(id) on delete cascade,
  quantity numeric not null default 0,
  unit text not null,
  location text check (location in ('pantry','fridge','freezer')) not null,
  expires_on date,
  note text,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

create table recipes (
  id uuid primary key default gen_random_uuid(),
  household_id uuid references households(id) on delete cascade,
  name text not null,
  tags text[],
  steps text,
  source_url text,
  yields numeric default 2,
  image_url text,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

create table recipe_ingredients (
  recipe_id uuid references recipes(id) on delete cascade,
  item_id uuid references items(id),
  name text, -- free text fallback if item_id null
  qty numeric,
  unit text,
  notes text,
  primary key (recipe_id, item_id, name)
);

create table meal_plan (
  id uuid primary key default gen_random_uuid(),
  household_id uuid references households(id) on delete cascade,
  week_start date not null, -- Monday of ISO week
  day int check (day between 1 and 7) not null, -- 1=Mon
  meal_slot text check (meal_slot in ('breakfast','lunch','dinner')) not null,
  recipe_id uuid references recipes(id),
  servings numeric default 2,
  unique (household_id, week_start, day, meal_slot)
);

create table shopping_lists (
  id uuid primary key default gen_random_uuid(),
  household_id uuid references households(id) on delete cascade,
  week_start date not null,
  store text,
  status text check (status in ('open','purchased','archived')) default 'open',
  created_at timestamptz default now()
);

create table shopping_list_items (
  id uuid primary key default gen_random_uuid(),
  list_id uuid references shopping_lists(id) on delete cascade,
  item_id uuid references items(id),
  name text, -- free text fallback
  needed_qty numeric,
  unit text,
  matched_inventory_qty numeric default 0,
  status text check (status in ('needed','in_cart','purchased','skipped')) default 'needed',
  category text
);

create table receipts (
  id uuid primary key default gen_random_uuid(),
  household_id uuid references households(id) on delete cascade,
  image_url text,
  store text,
  purchased_at timestamptz,
  parsed_json jsonb,
  created_at timestamptz default now()
);
```

### 3.2 Row Level Security (RLS)
```sql
alter table households enable row level security;
alter table household_members enable row level security;
alter table items enable row level security;
alter table inventory enable row level security;
alter table recipes enable row level security;
alter table recipe_ingredients enable row level security;
alter table meal_plan enable row level security;
alter table shopping_lists enable row level security;
alter table shopping_list_items enable row level security;
alter table receipts enable row level security;

-- helper: is member of household
create or replace function is_member(hid uuid) returns boolean as $$
  select exists (
    select 1 from household_members hm
    where hm.household_id = hid and hm.user_id = auth.uid()
  );
$$ language sql stable;

-- Policies (read/write only within household)
create policy "read household rows"
on households for select using (is_member(id));

create policy "update household rows"
on households for all using (is_member(id)) with check (is_member(id));

-- generic policy template for tables carrying household_id
do $$
declare t text;
begin
  foreach t in array array['items','inventory','recipes','meal_plan','shopping_lists','shopping_list_items','receipts'] loop
    execute format('
      create policy "select_%1$s" on %1$s for select using (is_member(household_id));
      create policy "ins_%1$s" on %1$s for insert with check (is_member(household_id));
      create policy "upd_%1$s" on %1$s for update using (is_member(household_id)) with check (is_member(household_id));
      create policy "del_%1$s" on %1$s for delete using (is_member(household_id));
    ', t);
  end loop;
end$$;
```

### 3.3 Realtime Channels
- Subscribe to `shopping_list_items` where `list_id in (open lists for household)`.
- Optionally subscribe to `inventory` changes (for widgets).

### 3.4 Storage
- Bucket: `receipts` (private). Objects named `{household_id}/{receipt_id}.jpg`.
- Signed URLs limited lifetime for client download.

---

## 4. iOS App Structure

```
App/
  Models/ (SwiftData + Codable mirrors of DB rows)
  Services/
    SupabaseClient.swift
    Repository/
      ItemsRepo.swift
      InventoryRepo.swift
      RecipesRepo.swift
      MealPlanRepo.swift
      ShoppingListRepo.swift
      ReceiptRepo.swift
    Sync/
      DeltaSyncManager.swift
      RealtimeManager.swift
    Vision/
      BarcodeScanner.swift
      ReceiptOCR.swift
    Utils/
      Units.swift
      Categorizer.swift
      DateHelpers.swift
  Features/
    Inventory/
      InventoryListView.swift
      ItemDetailView.swift
      AddItemFlow.swift
    Recipes/
      RecipeListView.swift
      RecipeDetailView.swift
      EditRecipeView.swift
    MealPlan/
      WeekPlannerView.swift
    Grocery/
      GroceryListView.swift
    Receipts/
      ReceiptCaptureView.swift
    Settings/
      HouseholdView.swift
      PreferencesView.swift
  Intents/
    AddToListIntent.swift
    WhatIsForDinnerIntent.swift
  Widgets/
    PantryWidget.swift
    MealWidget.swift
```

### 4.1 SwiftData Models (mirrors)
```swift
@Model final class SDItem {
  @Attribute(.unique) var id: UUID
  var name: String
  var unit: String
  var category: String?
  var barcode: String?
  init(id: UUID = UUID(), name: String, unit: String, category: String? = nil, barcode: String? = nil) {
    self.id = id; self.name = name; self.unit = unit; self.category = category; self.barcode = barcode
  }
}
```

### 4.2 VisionKit: Barcode Scan (MVP snippet)
```swift
import VisionKit
import AVFoundation

final class BarcodeScanner: NSObject, DataScannerViewControllerDelegate {
  private var scanner: DataScannerViewController?
  var onCode: ((String) -> Void)?

  func start(from controller: UIViewController) {
    guard DataScannerViewController.isSupported else { return }
    scanner = DataScannerViewController(recognizedDataTypes: [.barcode()],
                                        qualityLevel: .balanced,
                                        recognizesMultipleItems: false,
                                        isHighFrameRateTrackingEnabled: true,
                                        isGuidanceEnabled: true,
                                        isHighlightingEnabled: true)
    scanner?.delegate = self
    try? scanner?.startScanning()
    controller.present(scanner!, animated: true)
  }

  func dataScanner(_ dataScanner: DataScannerViewController,
                   didTapOn item: RecognizedItem) {
    if case .barcode(let barcode) = item {
      onCode?(barcode.payloadStringValue ?? "")
      dataScanner.dismiss(animated: true)
    }
  }
}
```

### 4.3 Receipt OCR (Phase 2)
- Use VisionKit `.text()` recognition; tokenize lines; map via alias dictionary per store.
- Write `ReceiptParser` with pluggable strategies: `Generic`, `Costco`, `WholeFoods` (regex).

### 4.4 Grocery Diff Algorithm (deterministic)
```swift
struct Ingredient { let itemId: UUID?; let name: String; let reqQty: Double; let unit: String }
struct StockLot { let itemId: UUID; let qty: Double; let unit: String; let expires: Date? }

func computeNeeded(ingredients: [Ingredient], lots: [StockLot]) -> [String: (qty: Double, unit: String)] {
  // 1) canonicalize to base units using Units.convert()
  // 2) sum by item/name
  // 3) subtract available qty preferring lots with earliest expiry
  // 4) floor at 0; then apply package rounding
  return [:]
}
```

### 4.5 App Intents (examples)
```swift
struct AddToListIntent: AppIntent {
  static var title: LocalizedStringResource = "Add to Grocery List"
  @Parameter(title: "Item") var name: String
  @Parameter(title: "Quantity") var qty: Double?
  @Parameter(title: "Unit") var unit: String?
  func perform() async throws -> some IntentResult {
    // call ShoppingListRepo.addFreeText(name, qty, unit)
    return .result()
  }
}
```

### 4.6 Widgets
- **MealWidget**: Today’s dinner + tap to open WeekPlanner.
- **PantryWidget**: “3 items expiring soon” + quick actions.

---

## 5. Unit System & Categorization

### 5.1 Canonical Units
- Mass: g (input: g, kg, oz, lb)  
- Volume: ml (input: ml, L, tsp, tbsp, cup, fl‑oz)  
- Count: piece

**Conversion table** (subset):
```
1 tsp = 5 ml
1 tbsp = 15 ml
1 cup = 240 ml
1 fl‑oz = 29.5735 ml
1 oz = 28.3495 g
1 lb = 453.592 g
```

### 5.2 Package Size Rounding
- Table `package_sizes(item_id, size, unit)` → e.g., milk: 1 L carton.  
- Needed 0.7 L → rounded to 1 L for shopping; surplus tracked as leftover.

### 5.3 Category/Aisle
- Start with rules: name contains “milk” → Dairy, “apple” → Produce.  
- (Phase 3) Train tiny classifier; fill dictionary via telemetry (“user moved to Produce”).

---

## 6. Sync Strategy

- **Modified timestamps** per table (client caches `last_synced_at`).  
- On foreground and periodic background, pull rows where `updated_at > last_synced_at`.  
- Push local pending ops as idempotent upserts.  
- Realtime for `shopping_list_items` (subscribe by `household_id`).  
- Conflict: **server‑wins** except for quantities → sum deltas when safe; otherwise prompt merge.

---

## 7. Error Handling & Offline

- All repos expose `State` with `isLoading`, `error`, `lastSync`.
- UI shows toast on failures; operations queued offline.
- Storage uploads retried with exponential backoff.

---

## 8. Analytics & Feature Flags

- Minimal analytics: number of scans, list generations, expiries used.  
- Remote config in Supabase table `feature_flags(key, enabled, rollout_pct)` read at startup.

---

## 9. Testing Strategy

### 9.1 Unit Tests
- Units conversion, grocery diff math, alias mapping for receipts, RLS policy smoke queries.

### 9.2 UI Tests
- Add inventory via barcode mock; generate list; mark purchased; verify pantry increments.

### 9.3 Snapshot/Golden
- Core screens with seeded data; verify layouts on iPhone 13/15/Pro Max.

### 9.4 Manual Test Matrix
- No account vs signed in; flaky network; two‑device realtime; DST boundary for BackgroundTasks.

---

## 10. CI/CD

- **Fastlane**: build, test, screenshots, TestFlight upload.  
- **Git tags**: `mvp-0.1.0`, `mvp-0.2.0` …; Release notes auto‑generated from PR titles.  
- Crash reporting: Xcode Organizer initially; later Sentry.

---

## 11. Security & Privacy

- **RLS default‑deny**; only `household_id` members see rows.  
- Store only needed receipt text; images private; provide “Delete all receipts” action.  
- Sign in with Apple preferred; JWT only over TLS.  
- Data export (JSON) & purge on request.

---

## 12. Rollout Plan

- **Sprint 1:** Inventory CRUD, SwiftData cache, ItemsRepo, basic UI.  
- **Sprint 2:** Recipes + Meal Plan, Grocery Diff, Units.  
- **Sprint 3:** Barcode scan, Realtime list sync, purchase→pantry flow.  
- **Sprint 4:** Notifications, Widgets, polish, TestFlight (10–20 users).  
- **Sprint 5:** Receipt OCR, per‑store aliases, category rules tuning.  
- **Sprint 6:** Onboarding, empty states, paywall strategy (if any).

---

## 13. Risk Register & Mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| OCR accuracy | Medium | Start with manual confirm UI; store alias corrections per store. |
| Unit chaos (tbsp vs grams) | High | Enforce canonical units; show conversions inline; maintain per‑item default unit. |
| Realtime conflicts | Medium | Server‑wins; aggregate quantities; audit trail to undo. |
| User fatigue entering items | High | Barcode first; fast “+1 / −1” gestures; batch actions. |
| App Store rejection (privacy) | Medium | Clear privacy policy; toggle cloud sync; data deletion. |

---

## 14. Developer Setup

1. `supabase init` → run schema + RLS SQL from §3.  
2. Create `receipts` private bucket.  
3. Generate Supabase service role & anon keys; store in Xcode config (Debug vs Release).  
4. `pod` none; **SPM only**: `supabase-swift`.  
5. Seed script: insert ~200 common items (milk, eggs, flour, …).

---

## 15. Future: “Use-up” Suggestions

- Daily job computes items expiring soon → recommend recipes from your library (simple tag+ingredient overlap).  
- Later: embed vectors (`pgvector`) for semantic match (“anything that uses leafy greens + chicken”).

---

## 16. Glossary

- **Canonical units:** Normalized unit system for math correctness.  
- **Household:** Group of users sharing data.  
- **Alias map:** Store‑specific mapping from receipt line text → canonical item.

---

## 17. MVP Definition of Done (DoD)

- End‑to‑end flow works offline & online.  
- Two devices in same household keep grocery list in sync within ~2s.  
- Barcode scan adds known item in ≤3 taps.  
- Generating list from 5 planned dinners produces correct quantities (unit‑converted).  
- Privacy policy & support link included; crashes < 1% of sessions on TestFlight.

---

## 18. Backlog Ideas (post‑v1)

- HomeKit / Siri “Pantry camera” experiments.  
- Store mapping (aisle order by store).  
- Multi‑store price compare.  
- Nutrition views and dietary filters.  
- Watch app for in‑store list checking.
