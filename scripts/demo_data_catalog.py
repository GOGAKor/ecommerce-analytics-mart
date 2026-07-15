"""Small deterministic catalog used by the demo-data generator."""

CATEGORIES = (
    ("Электроника", None),
    ("Смартфоны", 1),
    ("Ноутбуки", 1),
    ("Аудио", 1),
    ("Дом и кухня", None),
    ("Мелкая бытовая техника", 5),
    ("Посуда", 5),
    ("Одежда", None),
    ("Мужская одежда", 8),
    ("Женская одежда", 8),
    ("Спорт", None),
    ("Фитнес", 11),
    ("Туризм", 11),
    ("Красота", None),
    ("Уход за кожей", 14),
)

CHANNELS = (
    ("Direct", "direct"),
    ("Organic Search", "organic"),
    ("Paid Search", "paid_search"),
    ("Paid Social", "paid_social"),
    ("Email", "email"),
    ("Affiliate", "affiliate"),
    ("Referral", "referral"),
    ("Marketplace", "marketplace"),
)

PROMOCODES = (
    ("WELCOME10", "percentage", "10.00"),
    ("SPRING15", "percentage", "15.00"),
    ("SUMMER10", "percentage", "10.00"),
    ("AUTUMN12", "percentage", "12.00"),
    ("BLACKFRIDAY", "percentage", "25.00"),
    ("NEWYEAR20", "percentage", "20.00"),
    ("LOYALTY5", "percentage", "5.00"),
    ("EMAIL10", "percentage", "10.00"),
    ("APP500", "fixed", "500.00"),
    ("DELIVERY300", "fixed", "300.00"),
    ("VIP1000", "fixed", "1000.00"),
    ("WEEKEND7", "percentage", "7.00"),
)

FIRST_NAMES = (
    "Александр", "Анна", "Артём", "Виктория", "Дмитрий", "Екатерина",
    "Иван", "Мария", "Максим", "Наталья", "Михаил", "Ольга",
    "Павел", "Полина", "Роман", "София", "Сергей", "Татьяна",
)

LAST_NAMES = (
    "Иванов", "Петров", "Смирнов", "Кузнецов", "Попов", "Васильев",
    "Соколов", "Михайлов", "Новиков", "Фёдоров", "Морозов", "Волков",
    "Алексеев", "Лебедев", "Семёнов", "Егоров", "Павлов", "Козлов",
)

LOCATIONS = (
    ("Москва", "Москва", 2.2),
    ("Санкт-Петербург", "Санкт-Петербург", 1.5),
    ("Новосибирск", "Новосибирская область", 0.9),
    ("Екатеринбург", "Свердловская область", 1.0),
    ("Казань", "Республика Татарстан", 0.9),
    ("Нижний Новгород", "Нижегородская область", 0.8),
    ("Самара", "Самарская область", 0.7),
    ("Омск", "Омская область", 0.6),
    ("Ростов-на-Дону", "Ростовская область", 0.8),
    ("Уфа", "Республика Башкортостан", 0.7),
    ("Красноярск", "Красноярский край", 0.7),
    ("Пермь", "Пермский край", 0.6),
)

BRANDS = (
    "Aurora", "Boreal", "Caspian", "Delta", "Element", "Fjord",
    "Gamma", "Helios", "Impulse", "Juno", "Krona", "Lumina",
)

PAYMENT_METHODS = (
    "card", "bank_transfer", "cash_on_delivery", "digital_wallet", "gift_card"
)

SHIPPING_METHODS = ("courier", "pickup_point", "postal", "express")

RETURN_REASONS = (
    "damaged", "wrong_item", "not_as_described", "size_or_fit", "changed_mind", "other"
)

