# RestoManager

A full-featured restaurant management web app built with Ruby (stdlib `WEBrick` + `ERB` + `sqlite3`).

## Features
- Dashboard with live stats, recent orders, and low-stock alerts
- Menu management: categories, items, pricing, availability toggle
- Table management: seats, status (available/occupied/reserved)
- Order management: dine-in/takeaway/delivery, line items, discount, tax (5%), status workflow, payments (cash/card/UPI/other)
- Reservations: customer/table booking with status tracking
- Customer directory
- Staff management with roles
- Inventory tracking with reorder alerts and stock adjustments
- Reports: daily sales (14 days) and top-selling items

## Requirements
- Ruby 3.x
- `sqlite3` gem (and system sqlite3)

## Run
```bash
cd /home/mila/projects/restaurant_management
ruby app.rb
```
Then open http://localhost:4567

Optional: `PORT=8080 ruby app.rb`

## Data
SQLite database is created automatically at `data/restaurant.db` with seed data on first run.
