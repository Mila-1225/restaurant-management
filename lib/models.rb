require_relative "database"
require "time"

module Models
  module Helpers
    def self.now
      Time.now.strftime("%Y-%m-%d %H:%M:%S")
    end

    def self.money(v)
      format("%.2f", v.to_f)
    end

    def self.to_i_or_nil(v)
      return nil if v.nil? || v.to_s.strip == ""
      v.to_i
    end

    def self.to_f_or(v, default = 0.0)
      return default if v.nil? || v.to_s.strip == ""
      v.to_f
    end
  end

  module Category
    def self.all
      DB.execute("SELECT * FROM categories ORDER BY name")
    end

    def self.find(id)
      DB.get_first("SELECT * FROM categories WHERE id = ?", id)
    end

    def self.create(attrs)
      DB.execute("INSERT INTO categories (name, description) VALUES (?, ?)", attrs["name"].to_s.strip, attrs["description"].to_s.strip)
      DB.last_id
    end

    def self.update(id, attrs)
      DB.execute("UPDATE categories SET name=?, description=? WHERE id=?", attrs["name"].to_s.strip, attrs["description"].to_s.strip, id)
    end

    def self.delete(id)
      DB.execute("DELETE FROM categories WHERE id=?", id)
    end
  end

  module MenuItem
    def self.all
      DB.execute("SELECT m.*, c.name AS category_name FROM menu_items m LEFT JOIN categories c ON c.id=m.category_id ORDER BY c.name, m.name")
    end

    def self.available
      DB.execute("SELECT m.*, c.name AS category_name FROM menu_items m LEFT JOIN categories c ON c.id=m.category_id WHERE m.available=1 ORDER BY c.name, m.name")
    end

    def self.find(id)
      DB.get_first("SELECT m.*, c.name AS category_name FROM menu_items m LEFT JOIN categories c ON c.id=m.category_id WHERE m.id=?", id)
    end

    def self.create(attrs)
      DB.execute("INSERT INTO menu_items (category_id,name,description,price,available) VALUES (?,?,?,?,?)",
        Helpers.to_i_or_nil(attrs["category_id"]), attrs["name"].to_s.strip, attrs["description"].to_s.strip,
        Helpers.to_f_or(attrs["price"], 0.0), attrs["available"].to_s == "0" ? 0 : 1)
      DB.last_id
    end

    def self.update(id, attrs)
      DB.execute("UPDATE menu_items SET category_id=?, name=?, description=?, price=?, available=? WHERE id=?",
        Helpers.to_i_or_nil(attrs["category_id"]), attrs["name"].to_s.strip, attrs["description"].to_s.strip,
        Helpers.to_f_or(attrs["price"], 0.0), attrs["available"].to_s == "0" ? 0 : 1, id)
    end

    def self.delete(id)
      DB.execute("DELETE FROM menu_items WHERE id=?", id)
    end

    def self.toggle(id)
      DB.execute("UPDATE menu_items SET available = CASE WHEN available=1 THEN 0 ELSE 1 END WHERE id=?", id)
    end
  end

  module Table
    def self.all
      DB.execute("SELECT * FROM tables ORDER BY name")
    end

    def self.find(id)
      DB.get_first("SELECT * FROM tables WHERE id=?", id)
    end

    def self.create(attrs)
      DB.execute("INSERT INTO tables (name,seats,status,notes) VALUES (?,?,?,?)",
        attrs["name"].to_s.strip, Helpers.to_f_or(attrs["seats"], 4).to_i, attrs["status"].to_s.strip.empty? ? "available" : attrs["status"], attrs["notes"].to_s.strip)
      DB.last_id
    end

    def self.update(id, attrs)
      DB.execute("UPDATE tables SET name=?, seats=?, status=?, notes=? WHERE id=?",
        attrs["name"].to_s.strip, Helpers.to_f_or(attrs["seats"], 4).to_i, attrs["status"].to_s.strip, attrs["notes"].to_s.strip, id)
    end

    def self.delete(id)
      DB.execute("DELETE FROM tables WHERE id=?", id)
    end

    def self.set_status(id, status)
      DB.execute("UPDATE tables SET status=? WHERE id=?", status, id)
    end
  end

  module Customer
    def self.all
      DB.execute("SELECT * FROM customers ORDER BY created_at DESC")
    end

    def self.find(id)
      DB.get_first("SELECT * FROM customers WHERE id=?", id)
    end

    def self.create(attrs)
      DB.execute("INSERT INTO customers (name,phone,email,notes) VALUES (?,?,?,?)",
        attrs["name"].to_s.strip, attrs["phone"].to_s.strip, attrs["email"].to_s.strip, attrs["notes"].to_s.strip)
      DB.last_id
    end

    def self.update(id, attrs)
      DB.execute("UPDATE customers SET name=?, phone=?, email=?, notes=? WHERE id=?",
        attrs["name"].to_s.strip, attrs["phone"].to_s.strip, attrs["email"].to_s.strip, attrs["notes"].to_s.strip, id)
    end

    def self.delete(id)
      DB.execute("DELETE FROM customers WHERE id=?", id)
    end
  end

  module Staff
    def self.all
      DB.execute("SELECT * FROM staff ORDER BY name")
    end

    def self.active
      DB.execute("SELECT * FROM staff WHERE active=1 ORDER BY name")
    end

    def self.find(id)
      DB.get_first("SELECT * FROM staff WHERE id=?", id)
    end

    def self.create(attrs)
      DB.execute("INSERT INTO staff (name,role,phone,active) VALUES (?,?,?,?)",
        attrs["name"].to_s.strip, attrs["role"].to_s.strip, attrs["phone"].to_s.strip, attrs["active"].to_s == "0" ? 0 : 1)
      DB.last_id
    end

    def self.update(id, attrs)
      DB.execute("UPDATE staff SET name=?, role=?, phone=?, active=? WHERE id=?",
        attrs["name"].to_s.strip, attrs["role"].to_s.strip, attrs["phone"].to_s.strip, attrs["active"].to_s == "0" ? 0 : 1, id)
    end

    def self.delete(id)
      DB.execute("DELETE FROM staff WHERE id=?", id)
    end
  end

  module Reservation
    def self.all
      DB.execute(<<~SQL)
        SELECT r.*, c.name AS customer_name, c.phone AS customer_phone, t.name AS table_name
        FROM reservations r
        LEFT JOIN customers c ON c.id=r.customer_id
        LEFT JOIN tables t ON t.id=r.table_id
        ORDER BY r.reserved_at DESC
      SQL
    end

    def self.find(id)
      DB.get_first(<<~SQL, id)
        SELECT r.*, c.name AS customer_name, c.phone AS customer_phone, t.name AS table_name
        FROM reservations r LEFT JOIN customers c ON c.id=r.customer_id LEFT JOIN tables t ON t.id=r.table_id
        WHERE r.id=?
      SQL
    end

    def self.create(attrs)
      DB.execute("INSERT INTO reservations (customer_id,table_id,reserved_at,party_size,status,notes) VALUES (?,?,?,?,?,?)",
        Helpers.to_i_or_nil(attrs["customer_id"]), Helpers.to_i_or_nil(attrs["table_id"]),
        attrs["reserved_at"].to_s.strip, Helpers.to_f_or(attrs["party_size"], 2).to_i,
        attrs["status"].to_s.strip.empty? ? "booked" : attrs["status"], attrs["notes"].to_s.strip)
      id = DB.last_id
      sync_table_status_for(attrs["table_id"], attrs["reserved_at"])
      id
    end

    def self.update(id, attrs)
      old = find(id)
      DB.execute("UPDATE reservations SET customer_id=?, table_id=?, reserved_at=?, party_size=?, status=?, notes=? WHERE id=?",
        Helpers.to_i_or_nil(attrs["customer_id"]), Helpers.to_i_or_nil(attrs["table_id"]),
        attrs["reserved_at"].to_s.strip, Helpers.to_f_or(attrs["party_size"], 2).to_i,
        attrs["status"].to_s.strip, attrs["notes"].to_s.strip, id)
      sync_table_status_for(old["table_id"], old["reserved_at"]) if old
      sync_table_status_for(attrs["table_id"], attrs["reserved_at"])
    end

    def self.set_status(id, status)
      r = find(id)
      DB.execute("UPDATE reservations SET status=? WHERE id=?", status, id)
      sync_table_status_for(r["table_id"], r["reserved_at"]) if r
    end

    def self.delete(id)
      r = find(id)
      DB.execute("DELETE FROM reservations WHERE id=?", id)
      sync_table_status_for(r["table_id"], r["reserved_at"]) if r
    end

    def self.active_statuses
      %w[booked seated]
    end

    def self.conflicts_for(table_id, reserved_at, exclude_id = nil)
      return [] if table_id.to_s.strip.empty? || reserved_at.to_s.strip.empty?
      t = reserved_at.to_s.strip
      # Table shows "booked" from 20 minutes before booking time until 2 hours after booking time.
      # A requested arrival conflicts if it falls inside that blocked window.
      sql = <<~SQL
        SELECT r.*, c.name AS customer_name
        FROM reservations r LEFT JOIN customers c ON c.id=r.customer_id
        WHERE r.table_id = ?
          AND r.status IN ('booked','seated')
          AND datetime(replace(?, 'T',' ')) >= datetime(replace(r.reserved_at,'T',' '), '-20 minutes')
          AND datetime(replace(?, 'T',' ')) < datetime(replace(r.reserved_at,'T',' '), '+2 hours')
      SQL
      params = [table_id, t, t]
      if exclude_id
        sql += " AND r.id <> ?"
        params << exclude_id
      end
      sql += " ORDER BY r.reserved_at"
      DB.execute(sql, *params)
    end

    def self.available_tables(reserved_at, exclude_id = nil)
      tables = Table.all
      return tables if reserved_at.to_s.strip.empty?
      tables.select do |t|
        conflicts_for(t["id"], reserved_at, exclude_id).empty?
      end
    end

    def self.sync_table_status_for(table_id, _reserved_at = nil)
      return if table_id.to_s.strip.empty?
      now = Time.now.strftime("%Y-%m-%d %H:%M")
      has_open_order = DB.get_first("SELECT COUNT(*) AS c FROM orders WHERE table_id=? AND status IN ('open','preparing','served')", table_id)
      # Blocked from 20 minutes before booking until 2 hours after booking time.
      has_blocking = DB.get_first(<<~SQL, table_id, now, now)
        SELECT COUNT(*) AS c FROM reservations
        WHERE table_id = ?
          AND status IN ('booked','seated')
          AND datetime(replace(reserved_at,'T',' '), '-20 minutes') <= datetime(replace(?, 'T',' '))
          AND datetime(replace(reserved_at,'T',' '), '+2 hours') > datetime(replace(?, 'T',' '))
      SQL
      if has_open_order["c"].to_i > 0
        Table.set_status(table_id, "occupied")
      elsif has_blocking["c"].to_i > 0
        Table.set_status(table_id, "reserved")
      else
        Table.set_status(table_id, "available")
      end
    end
  end

  module Order
    def self.all
      DB.execute(<<~SQL)
        SELECT o.*, t.name AS table_name, c.name AS customer_name, s.name AS staff_name
        FROM orders o
        LEFT JOIN tables t ON t.id=o.table_id
        LEFT JOIN customers c ON c.id=o.customer_id
        LEFT JOIN staff s ON s.id=o.staff_id
        ORDER BY o.created_at DESC
      SQL
    end

    def self.find(id)
      DB.get_first(<<~SQL, id)
        SELECT o.*, t.name AS table_name, c.name AS customer_name, s.name AS staff_name
        FROM orders o
        LEFT JOIN tables t ON t.id=o.table_id
        LEFT JOIN customers c ON c.id=o.customer_id
        LEFT JOIN staff s ON s.id=o.staff_id
        WHERE o.id=?
      SQL
    end

    def self.items(order_id)
      DB.execute("SELECT * FROM order_items WHERE order_id=? ORDER BY id", order_id)
    end

    def self.payments(order_id)
      DB.execute("SELECT * FROM payments WHERE order_id=? ORDER BY paid_at DESC", order_id)
    end

    def self.create(attrs)
      DB.execute("INSERT INTO orders (table_id,customer_id,staff_id,status,order_type,notes,created_at) VALUES (?,?,?,?,?,?,?)",
        Helpers.to_i_or_nil(attrs["table_id"]), Helpers.to_i_or_nil(attrs["customer_id"]), Helpers.to_i_or_nil(attrs["staff_id"]),
        "open", attrs["order_type"].to_s.strip.empty? ? "dine_in" : attrs["order_type"], attrs["notes"].to_s.strip, Helpers.now)
      id = DB.last_id
      Table.set_status(attrs["table_id"], "occupied") if attrs["table_id"].to_s.strip != ""
      id
    end

    def self.update_meta(id, attrs)
      DB.execute("UPDATE orders SET table_id=?, customer_id=?, staff_id=?, order_type=?, notes=?, status=? WHERE id=?",
        Helpers.to_i_or_nil(attrs["table_id"]), Helpers.to_i_or_nil(attrs["customer_id"]), Helpers.to_i_or_nil(attrs["staff_id"]),
        attrs["order_type"].to_s.strip, attrs["notes"].to_s.strip, attrs["status"].to_s.strip, id)
    end

    def self.add_item(order_id, menu_item_id, qty, notes = "")
      mi = MenuItem.find(menu_item_id)
      return nil unless mi
      q = [qty.to_i, 1].max
      line = mi["price"].to_f * q
      DB.execute("INSERT INTO order_items (order_id,menu_item_id,name,price,quantity,line_total,notes) VALUES (?,?,?,?,?,?,?)",
        order_id, menu_item_id, mi["name"], mi["price"].to_f, q, line, notes.to_s.strip)
      recalc!(order_id)
      DB.last_id
    end

    def self.remove_item(order_id, item_id)
      DB.execute("DELETE FROM order_items WHERE id=? AND order_id=?", item_id, order_id)
      recalc!(order_id)
    end

    def self.recalc!(order_id)
      row = DB.get_first("SELECT COALESCE(SUM(line_total),0) AS s FROM order_items WHERE order_id=?", order_id)
      subtotal = row["s"].to_f
      order = find(order_id)
      discount = order ? order["discount"].to_f : 0.0
      taxable = [subtotal - discount, 0].max
      tax = (taxable * 0.05).round(2)
      total = (taxable + tax).round(2)
      DB.execute("UPDATE orders SET subtotal=?, tax=?, total=? WHERE id=?", subtotal.round(2), tax, total, order_id)
    end

    def self.set_discount(order_id, discount)
      DB.execute("UPDATE orders SET discount=? WHERE id=?", discount.to_f.round(2), order_id)
      recalc!(order_id)
    end

    def self.set_status(order_id, status)
      order = find(order_id)
      DB.execute("UPDATE orders SET status=?, closed_at=? WHERE id=?", status, ["paid","cancelled"].include?(status) ? Helpers.now : nil, order_id)
      if order && order["table_id"] && ["paid","cancelled"].include?(status)
        # free table if no other open orders
        other = DB.get_first("SELECT COUNT(*) AS c FROM orders WHERE table_id=? AND status IN ('open','preparing','served') AND id<>?", order["table_id"], order_id)
        Table.set_status(order["table_id"], "available") if other["c"].to_i == 0
      end
    end

    def self.add_payment(order_id, amount, method, reference = "")
      DB.execute("INSERT INTO payments (order_id,amount,method,reference,paid_at) VALUES (?,?,?,?,?)",
        order_id, amount.to_f, method.to_s.strip, reference.to_s.strip, Helpers.now)
      recalc!(order_id)
      order = find(order_id)
      paid = paid_amount(order_id)
      set_status(order_id, "paid") if order && paid >= order["total"].to_f - 0.01
      DB.last_id
    end

    def self.paid_amount(order_id)
      row = DB.get_first("SELECT COALESCE(SUM(amount),0) AS s FROM payments WHERE order_id=?", order_id)
      row["s"].to_f
    end

    def self.delete(id)
      order = find(id)
      DB.execute("DELETE FROM orders WHERE id=?", id)
      if order && order["table_id"]
        other = DB.get_first("SELECT COUNT(*) AS c FROM orders WHERE table_id=? AND status IN ('open','preparing','served')", order["table_id"])
        Table.set_status(order["table_id"], "available") if other["c"].to_i == 0
      end
    end
  end

  module Inventory
    def self.all
      DB.execute("SELECT * FROM inventory_items ORDER BY name")
    end

    def self.find(id)
      DB.get_first("SELECT * FROM inventory_items WHERE id=?", id)
    end

    def self.create(attrs)
      DB.execute("INSERT INTO inventory_items (name,unit,quantity,reorder_level,supplier,updated_at) VALUES (?,?,?,?,?,?)",
        attrs["name"].to_s.strip, attrs["unit"].to_s.strip.empty? ? "pcs" : attrs["unit"],
        Helpers.to_f_or(attrs["quantity"], 0), Helpers.to_f_or(attrs["reorder_level"], 0),
        attrs["supplier"].to_s.strip, Helpers.now)
      DB.last_id
    end

    def self.update(id, attrs)
      DB.execute("UPDATE inventory_items SET name=?, unit=?, quantity=?, reorder_level=?, supplier=?, updated_at=? WHERE id=?",
        attrs["name"].to_s.strip, attrs["unit"].to_s.strip, Helpers.to_f_or(attrs["quantity"], 0),
        Helpers.to_f_or(attrs["reorder_level"], 0), attrs["supplier"].to_s.strip, Helpers.now, id)
    end

    def self.adjust(id, delta)
      DB.execute("UPDATE inventory_items SET quantity = quantity + ?, updated_at=? WHERE id=?", delta.to_f, Helpers.now, id)
    end

    def self.delete(id)
      DB.execute("DELETE FROM inventory_items WHERE id=?", id)
    end

    def self.low_stock
      DB.execute("SELECT * FROM inventory_items WHERE quantity <= reorder_level ORDER BY quantity ASC")
    end
  end

  module Report
    def self.summary
      today = Time.now.strftime("%Y-%m-%d")
      {
        "orders_today" => DB.get_first("SELECT COUNT(*) AS c FROM orders WHERE date(created_at)=date(?)", today)["c"].to_i,
        "revenue_today" => DB.get_first("SELECT COALESCE(SUM(total),0) AS s FROM orders WHERE date(created_at)=date(?) AND status='paid'", today)["s"].to_f,
        "open_orders" => DB.get_first("SELECT COUNT(*) AS c FROM orders WHERE status IN ('open','preparing','served')")["c"].to_i,
        "reservations_today" => DB.get_first("SELECT COUNT(*) AS c FROM reservations WHERE date(reserved_at)=date(?) AND status IN ('booked','seated')", today)["c"].to_i,
        "total_customers" => DB.get_first("SELECT COUNT(*) AS c FROM customers")["c"].to_i,
        "menu_items" => DB.get_first("SELECT COUNT(*) AS c FROM menu_items")["c"].to_i,
        "low_stock" => DB.get_first("SELECT COUNT(*) AS c FROM inventory_items WHERE quantity <= reorder_level")["c"].to_i,
        "total_revenue" => DB.get_first("SELECT COALESCE(SUM(total),0) AS s FROM orders WHERE status='paid'")["s"].to_f
      }
    end

    def self.recent_orders(limit = 8)
      DB.execute(<<~SQL, limit)
        SELECT o.*, t.name AS table_name, c.name AS customer_name
        FROM orders o LEFT JOIN tables t ON t.id=o.table_id LEFT JOIN customers c ON c.id=o.customer_id
        ORDER BY o.created_at DESC LIMIT ?
      SQL
    end

    def self.sales_by_day(days = 7)
      DB.execute(<<~SQL, "-#{days} days")
        SELECT date(created_at) AS day, COUNT(*) AS orders, COALESCE(SUM(CASE WHEN status='paid' THEN total ELSE 0 END),0) AS revenue
        FROM orders
        WHERE date(created_at) >= date('now', ?)
        GROUP BY date(created_at)
        ORDER BY day DESC
      SQL
    end

    def self.top_items(limit = 5)
      DB.execute(<<~SQL, limit)
        SELECT name, SUM(quantity) AS qty, SUM(line_total) AS revenue
        FROM order_items GROUP BY name ORDER BY qty DESC LIMIT ?
      SQL
    end
  end
end
