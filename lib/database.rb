require "sqlite3"
require "fileutils"

module DB
  DB_PATH = File.expand_path("../data/restaurant.db", __dir__)

  def self.connection
    @connection ||= begin
      FileUtils.mkdir_p(File.dirname(DB_PATH))
      db = SQLite3::Database.new(DB_PATH)
      db.results_as_hash = true
      db.execute("PRAGMA foreign_keys = ON;")
      db
    end
  end

  def self.execute(sql, *params)
    connection.execute(sql, params)
  end

  def self.get_first(sql, *params)
    execute(sql, *params).first
  end

  def self.last_id
    connection.last_insert_row_id
  end

  def self.setup!
    db = connection
    db.execute_batch <<~SQL
      CREATE TABLE IF NOT EXISTS categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        description TEXT,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS menu_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        category_id INTEGER,
        name TEXT NOT NULL,
        description TEXT,
        price REAL NOT NULL DEFAULT 0,
        available INTEGER NOT NULL DEFAULT 1,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY(category_id) REFERENCES categories(id) ON DELETE SET NULL
      );

      CREATE TABLE IF NOT EXISTS tables (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        seats INTEGER NOT NULL DEFAULT 4,
        status TEXT NOT NULL DEFAULT 'available', -- available, occupied, reserved
        notes TEXT,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS customers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT,
        email TEXT,
        notes TEXT,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS staff (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        role TEXT NOT NULL DEFAULT 'server', -- manager, server, chef, cashier, host
        phone TEXT,
        active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS reservations (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        customer_id INTEGER,
        table_id INTEGER,
        reserved_at TEXT NOT NULL,
        party_size INTEGER NOT NULL DEFAULT 2,
        status TEXT NOT NULL DEFAULT 'booked', -- booked, seated, completed, cancelled
        notes TEXT,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY(customer_id) REFERENCES customers(id) ON DELETE SET NULL,
        FOREIGN KEY(table_id) REFERENCES tables(id) ON DELETE SET NULL
      );

      CREATE TABLE IF NOT EXISTS orders (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        table_id INTEGER,
        customer_id INTEGER,
        staff_id INTEGER,
        status TEXT NOT NULL DEFAULT 'open', -- open, preparing, served, paid, cancelled
        order_type TEXT NOT NULL DEFAULT 'dine_in', -- dine_in, takeaway, delivery
        notes TEXT,
        subtotal REAL NOT NULL DEFAULT 0,
        tax REAL NOT NULL DEFAULT 0,
        discount REAL NOT NULL DEFAULT 0,
        total REAL NOT NULL DEFAULT 0,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP,
        closed_at TEXT,
        FOREIGN KEY(table_id) REFERENCES tables(id) ON DELETE SET NULL,
        FOREIGN KEY(customer_id) REFERENCES customers(id) ON DELETE SET NULL,
        FOREIGN KEY(staff_id) REFERENCES staff(id) ON DELETE SET NULL
      );

      CREATE TABLE IF NOT EXISTS order_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        order_id INTEGER NOT NULL,
        menu_item_id INTEGER,
        name TEXT NOT NULL,
        price REAL NOT NULL,
        quantity INTEGER NOT NULL DEFAULT 1,
        line_total REAL NOT NULL,
        notes TEXT,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY(order_id) REFERENCES orders(id) ON DELETE CASCADE,
        FOREIGN KEY(menu_item_id) REFERENCES menu_items(id) ON DELETE SET NULL
      );

      CREATE TABLE IF NOT EXISTS payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        order_id INTEGER NOT NULL,
        amount REAL NOT NULL,
        method TEXT NOT NULL DEFAULT 'cash', -- cash, card, upi, other
        paid_at TEXT DEFAULT CURRENT_TIMESTAMP,
        reference TEXT,
        FOREIGN KEY(order_id) REFERENCES orders(id) ON DELETE CASCADE
      );

      CREATE TABLE IF NOT EXISTS inventory_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        unit TEXT NOT NULL DEFAULT 'pcs',
        quantity REAL NOT NULL DEFAULT 0,
        reorder_level REAL NOT NULL DEFAULT 0,
        supplier TEXT,
        updated_at TEXT DEFAULT CURRENT_TIMESTAMP
      );
    SQL
  end

  def self.seed_if_empty!
    return unless get_first("SELECT COUNT(*) AS c FROM categories")["c"].to_i == 0
    execute("INSERT INTO categories (name, description) VALUES (?, ?)", "Starters", "Appetizers and small bites")
    execute("INSERT INTO categories (name, description) VALUES (?, ?)", "Main Course", "Hearty main dishes")
    execute("INSERT INTO categories (name, description) VALUES (?, ?)", "Drinks", "Beverages and refreshments")
    execute("INSERT INTO categories (name, description) VALUES (?, ?)", "Desserts", "Sweet treats")

    execute("INSERT INTO menu_items (category_id,name,description,price,available) VALUES (1,'Garlic Bread','Toasted bread with garlic butter',4.99,1)")
    execute("INSERT INTO menu_items (category_id,name,description,price,available) VALUES (1,'Tomato Soup','Classic tomato soup with basil',5.49,1)")
    execute("INSERT INTO menu_items (category_id,name,description,price,available) VALUES (2,'Grilled Chicken','Herb-marinated grilled chicken with sides',12.99,1)")
    execute("INSERT INTO menu_items (category_id,name,description,price,available) VALUES (2,'Veg Pasta','Penne in creamy tomato sauce',10.49,1)")
    execute("INSERT INTO menu_items (category_id,name,description,price,available) VALUES (2,'Paneer Butter Masala','Paneer in rich buttery gravy',11.49,1)")
    execute("INSERT INTO menu_items (category_id,name,description,price,available) VALUES (3,'Lemonade','Fresh squeezed lemonade',2.99,1)")
    execute("INSERT INTO menu_items (category_id,name,description,price,available) VALUES (3,'Coffee','Freshly brewed coffee',2.49,1)")
    execute("INSERT INTO menu_items (category_id,name,description,price,available) VALUES (4,'Chocolate Cake','Rich chocolate layer cake',5.99,1)")

    [["T1",4],["T2",4],["T3",2],["T4",6],["T5",4],["T6",8]].each do |name,seats|
      execute("INSERT INTO tables (name,seats,status) VALUES (?,?,?)", name, seats, "available")
    end

    execute("INSERT INTO customers (name,phone,email) VALUES (?,?,?)", "Walk-in", nil, nil)
    execute("INSERT INTO customers (name,phone,email) VALUES (?,?,?)", "Anita Sharma", "555-0101", "anita@example.com")
    execute("INSERT INTO customers (name,phone,email) VALUES (?,?,?)", "Rahul Mehta", "555-0102", "rahul@example.com")

    [["Alex Morgan","manager","555-1001"],["Priya Singh","server","555-1002"],["Marco Diaz","chef","555-1003"],["Sam Lee","cashier","555-1004"]].each do |n,r,p|
      execute("INSERT INTO staff (name,role,phone,active) VALUES (?,?,?,1)", n, r, p)
    end

    [["Tomatoes","kg",25,5,"Fresh Farms"],["Chicken","kg",15,5,"City Meats"],["Coffee Beans","kg",8,2,"Roast Co"],["Flour","kg",20,5,"Grain Mill"]].each do |n,u,q,rl,s|
      execute("INSERT INTO inventory_items (name,unit,quantity,reorder_level,supplier) VALUES (?,?,?,?,?)", n,u,q,rl,s)
    end
  end
end
