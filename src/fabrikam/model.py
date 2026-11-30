"""Fabrikam Roasters demand model.

Shared by tools/generate_data.py (sales history in OneLake) and the POS simulator
notebook (live orders sent to the eventstream), so that live traffic matches the
historical baseline. Fabrikam Roasters is a fictional company; all data is synthetic.
"""
from __future__ import annotations

import datetime as dt

# --------------------------------------------------------------------------------------
# Master data
# --------------------------------------------------------------------------------------
# store_id, store_name, city, country_code, store_format, opened_on, seats,
# open_hour, close_hour (exclusive), latitude, longitude, base items per hour
STORES = [
    ("PRG-01", "Fabrikam Staroměstská",    "Praha",      "CZ", "flagship",      "2019-04-01", 60, 7, 21, 50.0870, 14.4210, 110),
    ("PRG-02", "Fabrikam Karlín",          "Praha",      "CZ", "office",        "2021-09-15", 35, 7, 19, 50.0925, 14.4500,  70),
    ("PRG-03", "Fabrikam Hlavní nádraží",  "Praha",      "CZ", "travel",        "2022-06-01", 20, 6, 22, 50.0831, 14.4353,  80),
    ("BRN-01", "Fabrikam Náměstí Svobody", "Brno",       "CZ", "neighbourhood", "2020-03-01", 40, 7, 20, 49.1951, 16.6080,  65),
    ("OVA-01", "Fabrikam Stodolní",        "Ostrava",    "CZ", "neighbourhood", "2023-02-01", 30, 8, 20, 49.8380, 18.2850,  50),
    ("BTS-01", "Fabrikam Staré Mesto",     "Bratislava", "SK", "neighbourhood", "2021-05-01", 38, 7, 20, 48.1440, 17.1080,  60),
    ("BTS-02", "Fabrikam Eurovea",         "Bratislava", "SK", "mall",          "2024-03-01", 45, 9, 21, 48.1405, 17.1220,  65),
    ("VIE-01", "Fabrikam Neubau",          "Wien",       "AT", "flagship",      "2022-10-01", 55, 7, 20, 48.2010, 16.3490, 100),
]

# product_id, product_name, category, serving, list_price_eur (current), unit_cost_eur,
# launched_on, share of items sold
PRODUCTS = [
    ("P001", "Espresso",                 "Espresso drinks", "hot",    2.40, 0.45, "2019-04-01", 0.070),
    ("P002", "Doppio",                   "Espresso drinks", "hot",    3.10, 0.70, "2019-04-01", 0.030),
    ("P003", "Americano",                "Espresso drinks", "hot",    3.00, 0.55, "2019-04-01", 0.060),
    ("P004", "Cappuccino",               "Milk drinks",     "hot",    3.60, 0.80, "2019-04-01", 0.110),
    ("P005", "Flat White",               "Milk drinks",     "hot",    3.90, 0.95, "2019-04-01", 0.090),
    ("P006", "Caffè Latte",              "Milk drinks",     "hot",    3.80, 0.90, "2019-04-01", 0.070),
    ("P007", "Oat Latte",                "Milk drinks",     "hot",    4.20, 1.10, "2021-01-15", 0.050),
    ("P008", "Mocha",                    "Milk drinks",     "hot",    4.30, 1.15, "2019-04-01", 0.030),
    ("P009", "Chai Latte",               "Tea & other",     "hot",    4.00, 1.00, "2020-10-01", 0.025),
    ("P010", "Hot Chocolate",            "Tea & other",     "hot",    3.70, 0.95, "2019-04-01", 0.030),
    ("P011", "Cold Brew",                "Cold drinks",     "cold",   4.10, 0.85, "2020-05-01", 0.020),
    ("P012", "Cold Brew Tonic",          "Cold drinks",     "cold",   4.60, 1.05, "2023-05-01", 0.010),
    ("P013", "Iced Latte",               "Cold drinks",     "cold",   4.20, 1.00, "2019-05-01", 0.025),
    ("P014", "Espresso Tonic",           "Cold drinks",     "cold",   4.50, 1.00, "2022-05-01", 0.010),
    ("P015", "Batch Brew Filter",        "Filter coffee",   "hot",    2.90, 0.50, "2019-04-01", 0.040),
    ("P016", "V60 Pour Over",            "Filter coffee",   "hot",    4.40, 1.20, "2019-04-01", 0.015),
    ("P017", "Black Tea",                "Tea & other",     "hot",    2.80, 0.40, "2019-04-01", 0.020),
    ("P018", "Matcha Latte",             "Tea & other",     "hot",    4.50, 1.40, "2022-02-01", 0.020),
    ("P019", "Butter Croissant",         "Bakery",          "food",   2.20, 0.70, "2019-04-01", 0.070),
    ("P020", "Almond Croissant",         "Bakery",          "food",   2.90, 1.00, "2019-04-01", 0.035),
    ("P021", "Cinnamon Roll",            "Bakery",          "food",   3.10, 1.05, "2020-01-10", 0.040),
    ("P022", "Banana Bread",             "Bakery",          "food",   3.00, 0.90, "2019-04-01", 0.030),
    ("P023", "Ham & Cheese Toast",       "Food",            "food",   4.90, 1.80, "2019-04-01", 0.035),
    ("P024", "Avocado Toast",            "Food",            "food",   6.50, 2.40, "2021-03-01", 0.020),
    ("P025", "House Blend Beans 250 g",  "Retail",          "retail", 9.90, 4.20, "2019-04-01", 0.012),
    ("P026", "Single Origin Beans 250 g", "Retail",         "retail", 13.50, 6.10, "2020-09-01", 0.006),
]

# Launched on the day of the lab; the POS already sells it, master data does not know it yet.
NEW_PRODUCT = ("P027", "Gingerbread Flat White", "Seasonal", "hot", 4.70, 1.25, None, 0.030)

# --------------------------------------------------------------------------------------
# Demand profiles
# --------------------------------------------------------------------------------------
HOUR_PROFILE = {
    "flagship":      {7: 0.6, 8: 1.0, 9: 1.2, 10: 1.3, 11: 1.1, 12: 1.0, 13: 1.1, 14: 1.2, 15: 1.2, 16: 1.0, 17: 0.8, 18: 0.6, 19: 0.4, 20: 0.3},
    "neighbourhood": {7: 0.5, 8: 0.9, 9: 1.1, 10: 1.2, 11: 1.1, 12: 1.0, 13: 1.0, 14: 1.1, 15: 1.1, 16: 1.0, 17: 0.8, 18: 0.6, 19: 0.4},
    "office":        {7: 1.4, 8: 2.0, 9: 1.6, 10: 1.1, 11: 1.0, 12: 1.3, 13: 1.2, 14: 0.9, 15: 0.9, 16: 0.7, 17: 0.5, 18: 0.3},
    "travel":        {6: 0.8, 7: 1.4, 8: 1.5, 9: 1.1, 10: 0.9, 11: 0.9, 12: 1.0, 13: 1.0, 14: 0.9, 15: 1.0, 16: 1.2, 17: 1.3, 18: 1.0, 19: 0.8, 20: 0.6, 21: 0.4},
    "mall":          {9: 0.4, 10: 0.7, 11: 0.9, 12: 1.1, 13: 1.2, 14: 1.2, 15: 1.3, 16: 1.3, 17: 1.2, 18: 1.0, 19: 0.8, 20: 0.5},
}

# Monday .. Sunday
WEEKDAY_FACTOR = {
    "flagship":      [0.95, 0.95, 1.00, 1.00, 1.10, 1.35, 1.20],
    "neighbourhood": [0.90, 0.90, 0.95, 1.00, 1.10, 1.30, 1.15],
    "office":        [1.00, 1.05, 1.05, 1.00, 0.95, 0.00, 0.00],   # closed at weekends
    "travel":        [1.05, 1.00, 1.00, 1.05, 1.20, 1.00, 1.15],
    "mall":          [0.80, 0.80, 0.85, 0.95, 1.10, 1.50, 1.20],
}

# Month 1..12 by serving type
SEASON = {
    "hot":    {1: 1.15, 2: 1.10, 3: 1.00, 4: 0.95, 5: 0.85, 6: 0.75, 7: 0.70, 8: 0.72, 9: 0.90, 10: 1.00, 11: 1.10, 12: 1.15},
    "cold":   {1: 0.20, 2: 0.25, 3: 0.45, 4: 0.70, 5: 1.10, 6: 1.60, 7: 1.90, 8: 1.80, 9: 1.10, 10: 0.60, 11: 0.35, 12: 0.25},
    "food":   {m: 1.0 for m in range(1, 13)},
    "retail": {1: 0.8, 2: 0.8, 3: 0.9, 4: 0.9, 5: 0.9, 6: 0.9, 7: 0.9, 8: 0.9, 9: 1.0, 10: 1.0, 11: 1.3, 12: 1.9},
}

HISTORY_START = dt.date(2025, 12, 1)   # Monday
HISTORY_END = dt.date(2026, 11, 29)    # Sunday, inclusive (52 full weeks)
PRICE_CHANGE = dt.date(2026, 3, 1)     # list prices went up ~5 % on this day
BASELINE_WEEKS = 8                     # warehouse baseline = last 8 weeks of history


def category_hour_factor(category: str, hour: int) -> float:
    if category == "Bakery":
        return 1.6 if hour <= 10 else (0.8 if hour >= 15 else 1.0)
    if category == "Food":
        return 1.9 if 11 <= hour <= 14 else 0.6
    if category == "Retail":
        return 1.3 if hour >= 14 else 0.8
    return 1.0


def trend(day: dt.date) -> float:
    """Slow organic growth, +1 % per month from the start of the history."""
    months = (day.year - HISTORY_START.year) * 12 + day.month - HISTORY_START.month
    return 1.0 + 0.01 * months


def day_adjustment(day: dt.date, hour: int) -> float:
    """Holidays and short opening days (same calendar for CZ, SK and AT)."""
    md = (day.month, day.day)
    if md in [(12, 25), (1, 1)]:
        return 0.0                       # closed
    if md == (12, 24):
        return 1.2 if hour < 14 else 0.0
    if md == (12, 31):
        return 1.0 if hour < 16 else 0.0
    if md == (12, 26):
        return 0.6
    if day == dt.date(2026, 4, 6):       # Easter Monday
        return 0.7
    return 1.0


def expected_items(store: tuple, product: tuple, day: dt.date, hour: int) -> float:
    """Expected number of items sold (Poisson mean) for one store, product, day and hour."""
    _, _, _, _, fmt, _, _, open_h, close_h, _, _, base = store
    if not (open_h <= hour < close_h):
        return 0.0
    _, _, category, serving, *_rest = product
    share = product[-1]
    return (base
            * HOUR_PROFILE[fmt].get(hour, 0.3)
            * WEEKDAY_FACTOR[fmt][day.isoweekday() - 1]
            * share
            * SEASON[serving][day.month]
            * category_hour_factor(category, hour)
            * trend(day)
            * day_adjustment(day, hour))


def baseline_days(weekday_iso: int) -> list[dt.date]:
    """The days the warehouse baseline averages over for a given ISO weekday."""
    start = HISTORY_END - dt.timedelta(days=7 * BASELINE_WEEKS - 1)
    days = [start + dt.timedelta(days=i) for i in range(7 * BASELINE_WEEKS)]
    return [d for d in days if d.isoweekday() == weekday_iso]


def baseline_expected(store: tuple, product: tuple, weekday_iso: int, hour: int) -> float:
    """Model expectation of the warehouse baseline (mean of the last 8 matching weekdays)."""
    days = baseline_days(weekday_iso)
    return sum(expected_items(store, product, d, hour) for d in days) / len(days)
