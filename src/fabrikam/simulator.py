"""Fabrikam Roasters POS simulator.

Sends live order lines (JSON) to a Fabric eventstream custom endpoint through its
Event Hub-compatible connection string. Traffic follows the same demand model as the
sales history, so a café that runs normally lands close to 100 % of its usual pace.

Embedded into notebooks/extended-a/pos_simulator.ipynb by tools/build_notebook.py.
Requires: azure-eventhub, tzdata (only when sending).
"""
from __future__ import annotations

import base64
import datetime as dt
import json
import random
import time
from zoneinfo import ZoneInfo

# from fabrikam.model import ...   (inlined in the notebook)

# Today's incidents at Fabrikam. Encoded so the story is not spoiled at a glance -
# decode it after the lab if you are curious.
SCENARIO = "eyJzaWxlbnRfc3RvcmUiOiAiQlJOLTAxIiwgInNpbGVudF9mb3JfbWludXRlcyI6IDI1LCAicHJvbW9fc3RvcmUiOiAiQlRTLTAyIiwgInByb21vX3Byb2R1Y3QiOiAiUDAxMiIsICJwcm9tb19zdG9yZV91cGxpZnQiOiAxLjM1LCAicHJvbW9faXRlbXNfcGVyX2hvdXIiOiAyNSwgIm5ld19wcm9kdWN0X2luX2FsbF9zdG9yZXMiOiB0cnVlfQ=="


def load_scenario() -> dict:
    return json.loads(base64.b64decode(SCENARIO))


class PosSimulator:
    def __init__(self, timezone: str = "Europe/Prague", demo_hour: int | None = None, seed: int | None = None):
        self.tz = ZoneInfo(timezone)
        self.demo_hour = demo_hour
        self.rng = random.Random(seed)
        self.scenario = load_scenario()
        self.started_utc = dt.datetime.now(dt.timezone.utc)
        self.stores = {s[0]: s for s in STORES}            # noqa: F821  (inlined)
        self.products = {p[0]: p for p in PRODUCTS}        # noqa: F821
        self.new_product = NEW_PRODUCT                     # noqa: F821
        # today's mood of each café: small random deviation from its usual pace
        self.today = {sid: self.rng.lognormvariate(0, 0.05) for sid in self.stores}
        self._seq = 0
        self._rate_cache: dict = {}

    # ---------------------------------------------------------------- demand
    def _rate(self, store_id: str, product_id: str, weekday: int, hour: int) -> float:
        """Items per hour for a store and product at a local weekday and hour."""
        key = (store_id, product_id, weekday, hour)
        if key not in self._rate_cache:
            store = self.stores[store_id]
            if product_id == self.new_product[0]:
                product = self.new_product
                share_ref = self.products["P005"]           # sells like a flat white ...
                rate = baseline_expected(store, share_ref, weekday, hour) * product[-1] / share_ref[-1]  # noqa: F821
            else:
                rate = baseline_expected(store, self.products[product_id], weekday, hour)  # noqa: F821
            rate *= CALIBRATION.get(f"{store_id}|{weekday}", 1.0)      # noqa: F821  (inlined)
            if store_id == self.scenario["promo_store"] and rate > 0:
                rate *= self.scenario["promo_store_uplift"]
                if product_id == self.scenario["promo_product"]:
                    rate += self.scenario["promo_items_per_hour"]
            self._rate_cache[key] = rate * self.today[store_id]
        return self._rate_cache[key]

    def local_hour(self, t_utc: dt.datetime) -> tuple[int, int]:
        local = t_utc.astimezone(self.tz)
        return local.isoweekday(), (self.demo_hour if self.demo_hour is not None else local.hour)

    def _silent(self, store_id: str, t_utc: dt.datetime) -> bool:
        if store_id != self.scenario["silent_store"]:
            return False
        outage_start = self.started_utc - dt.timedelta(minutes=self.scenario["silent_for_minutes"])
        return t_utc >= outage_start

    # ---------------------------------------------------------------- events
    def events_for_slice(self, start_utc: dt.datetime, seconds: int) -> list[dict]:
        weekday, hour = self.local_hour(start_utc)
        product_ids = list(self.products)
        if self.scenario.get("new_product_in_all_stores"):
            product_ids.append(self.new_product[0])
        events = []
        for store_id in self.stores:
            if self._silent(store_id, start_utc):
                continue
            for product_id in product_ids:
                mean_items = self._rate(store_id, product_id, weekday, hour) * seconds / 3600
                if mean_items <= 0:
                    continue
                items = _poisson(self.rng, mean_items)
                while items > 0:
                    qty = min(items, self.rng.choice([1, 1, 1, 1, 1, 2, 2, 3]))
                    items -= qty
                    t = start_utc + dt.timedelta(seconds=self.rng.uniform(0, seconds))
                    events.append(self._event(store_id, product_id, qty, t))
        events.sort(key=lambda e: e["event_time"])
        return events

    def _event(self, store_id: str, product_id: str, qty: int, t_utc: dt.datetime) -> dict:
        self._seq += 1
        product = self.new_product if product_id == self.new_product[0] else self.products[product_id]
        local = t_utc.astimezone(self.tz)
        return {
            "order_id": f"{store_id}-{local:%Y%m%d}-{self._seq:06d}",
            "event_time": t_utc.strftime("%Y-%m-%dT%H:%M:%S.") + f"{t_utc.microsecond // 1000:03d}Z",
            "store_id": store_id,
            "product_id": product_id,
            "quantity": qty,
            "unit_price_eur": product[4],
            "channel": "app" if self.rng.random() < 0.3 else "counter",
        }

    def backfill(self, minutes: int) -> list[dict]:
        events = []
        start = self.started_utc - dt.timedelta(minutes=minutes)
        for m in range(minutes):
            events += self.events_for_slice(start + dt.timedelta(minutes=m), 60)
        return events


def _poisson(rng: random.Random, mean: float) -> int:
    """Knuth's algorithm - fine for the small means we use per time slice."""
    if mean > 30:
        return max(0, round(rng.gauss(mean, mean ** 0.5)))
    limit, k, p = pow(2.718281828459045, -mean), 0, 1.0
    while True:
        p *= rng.random()
        if p <= limit:
            return k
        k += 1


def send(producer, events: list[dict]) -> int:
    """Send events in as few batches as possible. Returns the number sent."""
    from azure.eventhub import EventData
    sent = 0
    batch = producer.create_batch()
    for e in events:
        data = EventData(json.dumps(e))
        try:
            batch.add(data)
        except ValueError:                      # batch full
            producer.send_batch(batch)
            sent += len(batch)
            batch = producer.create_batch()
            batch.add(data)
    if len(batch):
        producer.send_batch(batch)
        sent += len(batch)
    return sent


def warm_up(connection_string: str, minutes: float = 5, every_seconds: int = 2,
            timezone: str = "Europe/Prague") -> None:
    """Send a trickle of sample orders so Fabric can detect the schema.

    Warm-up orders are dated 3 hours back and use channel = "warmup", so they never
    count in the live pulse (last 60 minutes).
    """
    from azure.eventhub import EventHubProducerClient
    sim = PosSimulator(timezone=timezone, demo_hour=11)
    producer = EventHubProducerClient.from_connection_string(connection_string)
    deadline = time.monotonic() + minutes * 60
    total = 0
    print(f"Sending warm-up orders for {minutes} min - add the Eventhouse destination now.")
    try:
        while time.monotonic() < deadline:
            t = dt.datetime.now(dt.timezone.utc) - dt.timedelta(hours=3)
            store_id = sim.rng.choice(list(sim.stores))
            product_id = sim.rng.choice(list(sim.products))
            event = sim._event(store_id, product_id, 1, t)
            event["channel"] = "warmup"
            total += send(producer, [event])
            time.sleep(every_seconds)
    finally:
        producer.close()
    print(f"Warm-up done - {total} sample orders sent.")


def run(connection_string: str, run_minutes: int = 30, backfill_minutes: int = 60,
        every_seconds: int = 10, timezone: str = "Europe/Prague", demo_hour: int | None = None) -> None:
    local_hour_now = dt.datetime.now(ZoneInfo(timezone)).hour
    if demo_hour is None and not (8 <= local_hour_now < 19):
        demo_hour = 11                          # most cafés are closed - pretend it is late morning
    sim = PosSimulator(timezone=timezone, demo_hour=demo_hour)
    weekday, hour = sim.local_hour(sim.started_utc)
    local_now = sim.started_utc.astimezone(sim.tz)
    print(f"Local time {local_now:%a %H:%M} ({timezone}), ISO weekday {weekday}, simulated hour {hour}")
    if demo_hour is not None:
        print(f"DEMO MODE: cafés behave as at {demo_hour}:00 -> set demo_hour = {demo_hour} in the KQL queries")

    dry_run = not connection_string
    producer = None
    if dry_run:
        print("No connection string - DRY RUN, printing sample events only.")
    else:
        from azure.eventhub import EventHubProducerClient
        producer = EventHubProducerClient.from_connection_string(connection_string)

    history = sim.backfill(backfill_minutes)
    total = len(history) if dry_run else send(producer, history)
    print(f"Backfill: {total} order lines for the last {backfill_minutes} minutes")
    if dry_run:
        for e in history[-3:]:
            print(json.dumps(e))
        return

    deadline = time.monotonic() + run_minutes * 60
    slice_start = sim.started_utc
    last_report = time.monotonic()
    try:
        while time.monotonic() < deadline:
            # wait until the slice is over, then send what happened in it (no events from the future)
            slice_end = slice_start + dt.timedelta(seconds=every_seconds)
            wait = (slice_end - dt.datetime.now(dt.timezone.utc)).total_seconds()
            if wait > 0:
                time.sleep(wait)
            total += send(producer, sim.events_for_slice(slice_start, every_seconds))
            slice_start = slice_end
            if time.monotonic() - last_report >= 60:
                print(f"{dt.datetime.now(sim.tz):%H:%M:%S}  {total} order lines sent so far")
                last_report = time.monotonic()
    finally:
        producer.close()
    print(f"Done - {total} order lines sent. Re-run this cell to keep the cafés open.")
