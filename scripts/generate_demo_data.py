"""Generate a realistic, deterministic e-commerce dataset as UTF-8 CSV files."""

from __future__ import annotations

import argparse
import calendar
import csv
import random
from collections import defaultdict
from dataclasses import dataclass
from datetime import UTC, date, datetime, time, timedelta
from decimal import Decimal, ROUND_HALF_UP
from pathlib import Path
from typing import Any

from scripts.demo_data_catalog import (
    BRANDS,
    CATEGORIES,
    CHANNELS,
    FIRST_NAMES,
    LAST_NAMES,
    LOCATIONS,
    PAYMENT_METHODS,
    PROMOCODES,
    RETURN_REASONS,
    SHIPPING_METHODS,
)


MONEY = Decimal("0.01")
TABLE_ORDER = (
    "categories",
    "marketing_channels",
    "promocodes",
    "customers",
    "products",
    "orders",
    "order_items",
    "payments",
    "shipments",
    "returns",
)


@dataclass(frozen=True)
class GenerationConfig:
    seed: int = 20260715
    customer_count: int = 1_000
    product_count: int = 250
    category_count: int = 15
    order_count: int = 8_000
    order_item_count: int | None = None
    start_date: date = date(2024, 1, 1)
    end_date: date = date(2025, 12, 31)

    @property
    def resolved_order_item_count(self) -> int:
        return self.order_item_count or round(self.order_count * 2.25)

    @property
    def return_count(self) -> int:
        return round(self.order_count * 0.0625)


def money(value: Decimal | float | int | str) -> Decimal:
    return Decimal(str(value)).quantize(MONEY, rounding=ROUND_HALF_UP)


def random_timestamp(rng: random.Random, start: date, end: date) -> datetime:
    days = (end - start).days
    selected = start + timedelta(days=rng.randint(0, max(days, 0)))
    return datetime.combine(
        selected,
        time(rng.randint(8, 22), rng.randint(0, 59), rng.randint(0, 59)),
        tzinfo=UTC,
    )


def seasonal_order_timestamp(
    rng: random.Random, start: date, end: date
) -> datetime:
    months: list[tuple[int, int]] = []
    cursor = date(start.year, start.month, 1)
    while cursor <= end:
        months.append((cursor.year, cursor.month))
        cursor = date(cursor.year + (cursor.month == 12), cursor.month % 12 + 1, 1)

    month_weights = {
        1: 0.85, 2: 0.72, 3: 0.82, 4: 0.90, 5: 0.95, 6: 1.00,
        7: 0.92, 8: 0.88, 9: 1.05, 10: 1.18, 11: 1.75, 12: 1.95,
    }
    year, month = rng.choices(
        months, weights=[month_weights[value[1]] for value in months], k=1
    )[0]
    first_day = max(start, date(year, month, 1))
    last_day = min(end, date(year, month, calendar.monthrange(year, month)[1]))
    return random_timestamp(rng, first_day, last_day)


def generate_reference_data(config: GenerationConfig) -> dict[str, list[dict[str, Any]]]:
    if not 1 <= config.category_count <= len(CATEGORIES):
        raise ValueError(f"category_count must be between 1 and {len(CATEGORIES)}")

    categories = [
        {
            "category_id": index,
            "parent_category_id": parent if parent and parent <= config.category_count else None,
            "category_name": name,
            "created_at": "2023-01-01T00:00:00+00:00",
        }
        for index, (name, parent) in enumerate(CATEGORIES[: config.category_count], 1)
    ]
    channels = [
        {
            "channel_id": index,
            "channel_name": name,
            "channel_type": channel_type,
            "is_active": True,
            "created_at": "2023-01-01T00:00:00+00:00",
        }
        for index, (name, channel_type) in enumerate(CHANNELS, 1)
    ]
    promocodes = [
        {
            "promocode_id": index,
            "code": code,
            "discount_type": discount_type,
            "discount_value": money(value),
            "valid_from": "2024-01-01T00:00:00+00:00",
            "valid_to": "2025-12-31T23:59:59+00:00",
            "is_active": True,
            "created_at": "2023-12-01T00:00:00+00:00",
        }
        for index, (code, discount_type, value) in enumerate(PROMOCODES, 1)
    ]
    return {
        "categories": categories,
        "marketing_channels": channels,
        "promocodes": promocodes,
    }


def generate_customers(
    rng: random.Random, config: GenerationConfig
) -> list[dict[str, Any]]:
    earliest_registration = config.start_date - timedelta(days=365)
    latest_registration = config.end_date - timedelta(days=45)
    location_weights = [location[2] for location in LOCATIONS]
    customers: list[dict[str, Any]] = []
    for customer_id in range(1, config.customer_count + 1):
        city, region, _ = rng.choices(LOCATIONS, weights=location_weights, k=1)[0]
        registered_at = random_timestamp(
            rng, earliest_registration, latest_registration
        )
        birth_date = date(1960, 1, 1) + timedelta(days=rng.randint(0, 16_000))
        customers.append(
            {
                "customer_id": customer_id,
                "first_name": rng.choice(FIRST_NAMES),
                "last_name": rng.choice(LAST_NAMES),
                "email": f"customer{customer_id:04d}@example.test",
                "city": city,
                "region": region,
                "birth_date": birth_date,
                "gender": rng.choices(
                    ("female", "male", "non_binary", "not_specified"),
                    weights=(48, 48, 1, 3),
                    k=1,
                )[0],
                "registered_at": registered_at,
                "created_at": registered_at,
                "updated_at": registered_at,
                "_loyalty_weight": 5 if customer_id <= max(1, config.customer_count // 4) else 1,
            }
        )
    return customers


def generate_products(
    rng: random.Random, config: GenerationConfig
) -> list[dict[str, Any]]:
    products: list[dict[str, Any]] = []
    added_at = datetime.combine(config.start_date, time.min, tzinfo=UTC) - timedelta(days=60)
    for product_id in range(1, config.product_count + 1):
        category_id = (product_id - 1) % config.category_count + 1
        brand = BRANDS[(product_id - 1) % len(BRANDS)]
        base_cost = money(rng.uniform(250, 65_000))
        margin_multiplier = Decimal(str(rng.uniform(1.15, 2.45)))
        retail_price = money(base_cost * margin_multiplier)
        category_name = CATEGORIES[category_id - 1][0]
        products.append(
            {
                "product_id": product_id,
                "category_id": category_id,
                "product_name": f"{brand} {category_name} {product_id:03d}",
                "sku": f"SKU-{product_id:05d}",
                "brand": brand,
                "cost_price": base_cost,
                "retail_price": retail_price,
                "added_at": added_at,
                "is_active": True,
                "created_at": added_at,
                "updated_at": added_at,
            }
        )
    return products


def order_statuses(rng: random.Random, count: int) -> list[str]:
    status_counts = {
        "delivered": round(count * 0.80),
        "cancelled": round(count * 0.10),
        "refunded": round(count * 0.05),
        "shipped": round(count * 0.025),
        "processing": round(count * 0.0125),
    }
    status_counts["paid"] = count - sum(status_counts.values())
    statuses = [status for status, amount in status_counts.items() for _ in range(amount)]
    rng.shuffle(statuses)
    return statuses


def generate_orders(
    rng: random.Random,
    config: GenerationConfig,
    customers: list[dict[str, Any]],
) -> list[dict[str, Any]]:
    timestamps = sorted(
        seasonal_order_timestamp(rng, config.start_date, config.end_date)
        for _ in range(config.order_count)
    )
    statuses = order_statuses(rng, config.order_count)
    orders: list[dict[str, Any]] = []
    for order_id, (order_date, status) in enumerate(zip(timestamps, statuses), 1):
        eligible = [row for row in customers if row["registered_at"] <= order_date]
        customer = rng.choices(
            eligible, weights=[row["_loyalty_weight"] for row in eligible], k=1
        )[0]
        promocode_id = rng.randint(1, len(PROMOCODES)) if rng.random() < 0.30 else None
        orders.append(
            {
                "order_id": order_id,
                "customer_id": customer["customer_id"],
                "channel_id": rng.randint(1, len(CHANNELS)),
                "promocode_id": promocode_id,
                "order_date": order_date,
                "order_status": status,
                "delivery_city": customer["city"],
                "created_at": order_date,
                "updated_at": order_date,
            }
        )
    return orders


def allocate_item_counts(rng: random.Random, config: GenerationConfig) -> list[int]:
    target = config.resolved_order_item_count
    if not config.order_count <= target <= config.order_count * 5:
        raise ValueError("order_item_count must be between order_count and 5 * order_count")
    counts = [1] * config.order_count
    remaining = target - config.order_count
    while remaining:
        index = rng.randrange(config.order_count)
        if counts[index] < 5:
            counts[index] += 1
            remaining -= 1
    return counts


def generate_order_items(
    rng: random.Random,
    config: GenerationConfig,
    orders: list[dict[str, Any]],
    products: list[dict[str, Any]],
) -> list[dict[str, Any]]:
    item_counts = allocate_item_counts(rng, config)
    product_by_id = {row["product_id"]: row for row in products}
    items: list[dict[str, Any]] = []
    order_item_id = 1
    for order, item_count in zip(orders, item_counts):
        product_ids = rng.sample(range(1, config.product_count + 1), item_count)
        for product_id in product_ids:
            product = product_by_id[product_id]
            quantity = rng.choices((1, 2, 3, 4), weights=(72, 20, 6, 2), k=1)[0]
            unit_price = money(product["retail_price"] * Decimal(str(rng.uniform(0.96, 1.04))))
            discount_rate = Decimal("0")
            if order["promocode_id"] is not None:
                promo = PROMOCODES[order["promocode_id"] - 1]
                if promo[1] == "percentage":
                    discount_rate = Decimal(promo[2]) / 100
                else:
                    discount_rate = min(Decimal("0.15"), Decimal(promo[2]) / (unit_price * quantity))
            elif rng.random() < 0.08:
                discount_rate = Decimal("0.05")
            discount_amount = money(unit_price * quantity * discount_rate)
            items.append(
                {
                    "order_item_id": order_item_id,
                    "order_id": order["order_id"],
                    "product_id": product_id,
                    "quantity": quantity,
                    "unit_price": unit_price,
                    "unit_cost": product["cost_price"],
                    "discount_amount": discount_amount,
                    "created_at": order["order_date"],
                }
            )
            order_item_id += 1
    return items


def order_totals(items: list[dict[str, Any]]) -> dict[int, Decimal]:
    totals: dict[int, Decimal] = defaultdict(lambda: Decimal("0"))
    for item in items:
        totals[item["order_id"]] += (
            item["unit_price"] * item["quantity"] - item["discount_amount"]
        )
    return {order_id: money(total) for order_id, total in totals.items()}


def generate_payments(
    rng: random.Random,
    orders: list[dict[str, Any]],
    totals: dict[int, Decimal],
) -> list[dict[str, Any]]:
    payments: list[dict[str, Any]] = []
    payment_id = 1
    extra_failed_orders = set(rng.sample([row["order_id"] for row in orders], round(len(orders) * 0.05)))
    for order in orders:
        if order["order_id"] in extra_failed_orders:
            payments.append(
                {
                    "payment_id": payment_id,
                    "order_id": order["order_id"],
                    "payment_method": rng.choice(PAYMENT_METHODS),
                    "payment_status": "failed",
                    "amount": totals[order["order_id"]],
                    "paid_at": None,
                    "created_at": order["order_date"] + timedelta(minutes=5),
                }
            )
            payment_id += 1
        status = order["order_status"]
        payment_status = "failed" if status == "cancelled" else "refunded" if status == "refunded" else "succeeded"
        paid_at = None if status == "cancelled" else order["order_date"] + timedelta(minutes=rng.randint(2, 90))
        payments.append(
            {
                "payment_id": payment_id,
                "order_id": order["order_id"],
                "payment_method": rng.choice(PAYMENT_METHODS),
                "payment_status": payment_status,
                "amount": totals[order["order_id"]],
                "paid_at": paid_at,
                "created_at": order["order_date"] + timedelta(minutes=1),
            }
        )
        payment_id += 1
    return payments


def align_payment_refund_statuses(
    payments: list[dict[str, Any]],
    returns: list[dict[str, Any]],
    items: list[dict[str, Any]],
    totals: dict[int, Decimal],
) -> list[dict[str, Any]]:
    """Distinguish full and partial completed refunds without mutating rows."""
    order_by_item = {row["order_item_id"]: row["order_id"] for row in items}
    completed_refunds: dict[int, Decimal] = defaultdict(lambda: Decimal("0"))
    for row in returns:
        if row["return_status"] == "refunded":
            completed_refunds[order_by_item[row["order_item_id"]]] += row[
                "refund_amount"
            ]

    aligned: list[dict[str, Any]] = []
    for row in payments:
        if row["payment_status"] not in {"succeeded", "refunded"}:
            aligned.append(dict(row))
            continue
        order_id = row["order_id"]
        completed_amount = money(completed_refunds[order_id])
        if completed_amount == 0:
            aligned.append(dict(row))
            continue
        payment_status = (
            "refunded"
            if completed_amount == totals[order_id]
            else "partially_refunded"
        )
        aligned.append({**row, "payment_status": payment_status})
    return aligned


def generate_shipments(
    rng: random.Random, orders: list[dict[str, Any]]
) -> list[dict[str, Any]]:
    shipments: list[dict[str, Any]] = []
    for order in orders:
        if order["order_status"] == "cancelled":
            continue
        status = order["order_status"]
        shipped_at = order["order_date"] + timedelta(days=rng.randint(1, 3))
        delivered_at = shipped_at + timedelta(days=rng.randint(1, 8))
        shipment_status = "delivered"
        if status in {"paid", "processing"}:
            shipment_status = "packed" if status == "processing" else "pending"
            shipped_at = None
            delivered_at = None
        elif status == "shipped":
            shipment_status = "in_transit"
            delivered_at = None
        shipments.append(
            {
                "shipment_id": len(shipments) + 1,
                "order_id": order["order_id"],
                "shipping_method": rng.choice(SHIPPING_METHODS),
                "shipment_status": shipment_status,
                "shipped_at": shipped_at,
                "delivered_at": delivered_at,
                "shipping_cost": money(rng.choice((0, 199, 299, 399, 599, 899))),
                "created_at": order["order_date"],
                "updated_at": delivered_at or shipped_at or order["order_date"],
            }
        )
    return shipments


def generate_returns(
    rng: random.Random,
    config: GenerationConfig,
    orders: list[dict[str, Any]],
    items: list[dict[str, Any]],
    shipments: list[dict[str, Any]],
) -> list[dict[str, Any]]:
    items_by_order: dict[int, list[dict[str, Any]]] = defaultdict(list)
    for item in items:
        items_by_order[item["order_id"]].append(item)
    shipment_by_order = {row["order_id"]: row for row in shipments}
    refunded = [row for row in orders if row["order_status"] == "refunded"]
    delivered = [row for row in orders if row["order_status"] == "delivered"]
    selected = refunded[: config.return_count]
    if len(selected) < config.return_count:
        selected.extend(rng.sample(delivered, config.return_count - len(selected)))

    returns: list[dict[str, Any]] = []
    for order in selected:
        item = rng.choice(items_by_order[order["order_id"]])
        quantity = rng.randint(1, item["quantity"])
        line_total = item["quantity"] * item["unit_price"] - item["discount_amount"]
        refund_amount = money(line_total * Decimal(quantity) / Decimal(item["quantity"]))
        delivered_at = shipment_by_order[order["order_id"]]["delivered_at"]
        requested_at = delivered_at + timedelta(days=rng.randint(1, 21))
        return_status = "refunded" if order["order_status"] == "refunded" else rng.choice(("approved", "received", "refunded"))
        received_at = requested_at + timedelta(days=rng.randint(2, 10)) if return_status in {"received", "refunded"} else None
        returns.append(
            {
                "return_id": len(returns) + 1,
                "order_item_id": item["order_item_id"],
                "quantity": quantity,
                "return_reason": rng.choice(RETURN_REASONS),
                "return_status": return_status,
                "requested_at": requested_at,
                "received_at": received_at,
                "refund_amount": refund_amount,
                "created_at": requested_at,
            }
        )
    return returns


def public_rows(rows: list[dict[str, Any]]) -> list[dict[str, Any]]:
    return [{key: value for key, value in row.items() if not key.startswith("_")} for row in rows]


def generate_dataset(config: GenerationConfig = GenerationConfig()) -> dict[str, list[dict[str, Any]]]:
    rng = random.Random(config.seed)
    references = generate_reference_data(config)
    customers = generate_customers(rng, config)
    products = generate_products(rng, config)
    orders = generate_orders(rng, config, customers)
    items = generate_order_items(rng, config, orders, products)
    totals = order_totals(items)
    payments = generate_payments(rng, orders, totals)
    shipments = generate_shipments(rng, orders)
    returns = generate_returns(rng, config, orders, items, shipments)
    payments = align_payment_refund_statuses(payments, returns, items, totals)
    dataset = {
        **references,
        "customers": public_rows(customers),
        "products": products,
        "orders": orders,
        "order_items": items,
        "payments": payments,
        "shipments": shipments,
        "returns": returns,
    }
    return {table: dataset[table] for table in TABLE_ORDER}


def serialize(value: Any) -> Any:
    if value is None:
        return ""
    if isinstance(value, (date, datetime)):
        return value.isoformat()
    if isinstance(value, bool):
        return "true" if value else "false"
    return value


def write_dataset(dataset: dict[str, list[dict[str, Any]]], output: Path) -> None:
    output.mkdir(parents=True, exist_ok=True)
    for table_name, rows in dataset.items():
        if not rows:
            raise ValueError(f"Cannot write empty table: {table_name}")
        with (output / f"{table_name}.csv").open("w", encoding="utf-8", newline="") as handle:
            writer = csv.DictWriter(handle, fieldnames=list(rows[0]))
            writer.writeheader()
            writer.writerows(
                {key: serialize(value) for key, value in row.items()} for row in rows
            )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=Path("data/processed"))
    parser.add_argument("--seed", type=int, default=GenerationConfig.seed)
    args = parser.parse_args()
    config = GenerationConfig(seed=args.seed)
    dataset = generate_dataset(config)
    write_dataset(dataset, args.output)
    counts = ", ".join(f"{name}={len(rows)}" for name, rows in dataset.items())
    print(f"Generated deterministic dataset ({counts}) in {args.output}")


if __name__ == "__main__":
    main()
