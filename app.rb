#!/usr/bin/env ruby
# frozen_string_literal: true
require "webrick"
require "erb"
require "json"
require "cgi"
require_relative "lib/database"
require_relative "lib/models"

DB.setup!
DB.seed_if_empty!

class App
  VIEWS = File.expand_path("views", __dir__)

  def initialize
    @layout = ERB.new(File.read(File.join(VIEWS, "layout.erb")))
  end

  def call(req, res)
    @req = req
    @res = res
    @params = parse_params(req)
    @flash = @params["_flash"]
    route(req)
  rescue => e
    @res.status = 500
    @res.content_type = "text/html"
    @res.body = "<h1>500 Internal Server Error</h1><pre>#{ERB::Util.html_escape(e.message)}\n#{ERB::Util.html_escape(e.backtrace.first(8).join("\n"))}</pre>"
  end

  private

  def parse_params(req)
    p = {}
    req.query.each { |k, v| p[utf8(k)] = utf8(v) }
    body = ""
    begin
      body = req.body.to_s
    rescue StandardError
      body = ""
    end
    unless body.empty?
      body.split("&").each do |pair|
        k, v = pair.split("=", 2).map { |x| utf8(CGI.unescape(x.to_s.gsub("+", " "))) }
        p[k] = v
      end
    end
    p
  end

  def utf8(value)
    value.to_s.dup.force_encoding(Encoding::UTF_8)
  end

  def customer_lookup
    phone = normalize_phone(@params["phone"])
    customer = nil
    if !phone.empty?
      customer = DB.get_first("SELECT * FROM customers WHERE phone = ? LIMIT 1", phone)
    end
    @res.status = 200
    @res.content_type = "application/json; charset=utf-8"
    @res.body = JSON.generate({ found: !customer.nil?, customer: customer })
  end

  def tables_availability
    at = @params["at"].to_s.strip
    exclude_id = @params["exclude_id"].to_s.strip
    exclude_id = nil if exclude_id.empty?
    tables = Models::Table.all
    available = []
    reserved = []
    tables.each do |t|
      conflicts = at.empty? ? [] : Models::Reservation.conflicts_for(t["id"], at, exclude_id)
      row = { "id" => t["id"], "name" => t["name"], "seats" => t["seats"], "status" => t["status"], "conflicts" => conflicts.map { |c| { "id" => c["id"], "reserved_at" => c["reserved_at"], "customer_name" => c["customer_name"] } } }
      if conflicts.empty?
        available << row
      else
        reserved << row
      end
    end
    @res.status = 200
    @res.content_type = "application/json; charset=utf-8"
    @res.body = JSON.generate({ at: at, available: available, reserved: reserved })
  end

  def normalize_phone(phone)
    utf8(phone).strip
  end

  def find_or_create_customer!(name:, phone:)
    name = name.to_s.strip
    phone = normalize_phone(phone)
    return [nil, "Customer name is required when phone number is provided."] if !phone.empty? && name.empty?

    existing = nil
    existing = DB.get_first("SELECT * FROM customers WHERE phone = ? LIMIT 1", phone) if !phone.empty?
    existing ||= DB.get_first("SELECT * FROM customers WHERE lower(name)=lower(?) AND ((phone IS NULL OR phone='') AND ?='') LIMIT 1", name, phone) if !name.empty?

    if existing
      # update name/phone if new info provided (no duplicate record)
      new_name = name.empty? ? existing["name"] : name
      new_phone = phone.empty? ? existing["phone"].to_s : phone
      DB.execute("UPDATE customers SET name=?, phone=? WHERE id=?", new_name, new_phone, existing["id"])
      return [existing["id"], nil]
    end

    return [nil, nil] if name.empty? && phone.empty?
    cid = Models::Customer.create({ "name" => name, "phone" => phone, "email" => "", "notes" => "" })
    [cid, nil]
  end

  def route(req)
    m = req.request_method
    path = req.path

    return serve_static(req) if m == "GET" && path.start_with?("/public/")

    return dashboard if m == "GET" && path == "/"
    return customer_lookup if m == "GET" && path == "/api/customers/lookup"
    return tables_availability if m == "GET" && path == "/api/tables/availability"

    return menu_index if m == "GET" && path == "/menu"
    return menu_new if m == "GET" && path == "/menu/new"
    return menu_create if m == "POST" && path == "/menu"
    if m == "GET" && path =~ %r{\A/menu/(\d+)/edit\z}; return menu_edit($1.to_i); end
    if m == "POST" && path =~ %r{\A/menu/(\d+)/toggle\z}; return menu_toggle($1.to_i); end
    if m == "POST" && path =~ %r{\A/menu/(\d+)/delete\z}; return menu_delete($1.to_i); end
    if m == "POST" && path =~ %r{\A/menu/(\d+)\z}; return menu_update($1.to_i); end

    return categories_index if m == "GET" && path == "/categories"
    return category_create if m == "POST" && path == "/categories"
    if m == "POST" && path =~ %r{\A/categories/(\d+)/delete\z}; return category_delete($1.to_i); end
    if m == "POST" && path =~ %r{\A/categories/(\d+)\z}; return category_update($1.to_i); end

    return tables_index if m == "GET" && path == "/tables"
    return table_create if m == "POST" && path == "/tables"
    if m == "POST" && path =~ %r{\A/tables/(\d+)/status\z}; return table_status($1.to_i); end
    if m == "POST" && path =~ %r{\A/tables/(\d+)/delete\z}; return table_delete($1.to_i); end
    if m == "POST" && path =~ %r{\A/tables/(\d+)\z}; return table_update($1.to_i); end

    return customers_index if m == "GET" && path == "/customers"
    return customer_create if m == "POST" && path == "/customers"
    if m == "GET" && path =~ %r{\A/customers/(\d+)/edit\z}; return customer_edit($1.to_i); end
    if m == "POST" && path =~ %r{\A/customers/(\d+)/delete\z}; return customer_delete($1.to_i); end
    if m == "POST" && path =~ %r{\A/customers/(\d+)\z}; return customer_update($1.to_i); end

    return staff_index if m == "GET" && path == "/staff"
    return staff_create if m == "POST" && path == "/staff"
    if m == "GET" && path =~ %r{\A/staff/(\d+)/edit\z}; return staff_edit($1.to_i); end
    if m == "POST" && path =~ %r{\A/staff/(\d+)/delete\z}; return staff_delete($1.to_i); end
    if m == "POST" && path =~ %r{\A/staff/(\d+)\z}; return staff_update($1.to_i); end

    return reservations_index if m == "GET" && path == "/reservations"
    return reservation_create if m == "POST" && path == "/reservations"
    if m == "GET" && path =~ %r{\A/reservations/(\d+)/edit\z}; return reservation_edit($1.to_i); end
    if m == "POST" && path =~ %r{\A/reservations/(\d+)/status\z}; return reservation_status($1.to_i); end
    if m == "POST" && path =~ %r{\A/reservations/(\d+)/delete\z}; return reservation_delete($1.to_i); end
    if m == "POST" && path =~ %r{\A/reservations/(\d+)\z}; return reservation_update($1.to_i); end

    return orders_index if m == "GET" && path == "/orders"
    return order_new if m == "GET" && path == "/orders/new"
    return order_create if m == "POST" && path == "/orders"
    if m == "POST" && path =~ %r{\A/orders/(\d+)/items/(\d+)/delete\z}; return order_remove_item($1.to_i, $2.to_i); end
    if m == "POST" && path =~ %r{\A/orders/(\d+)/items\z}; return order_add_item($1.to_i); end
    if m == "POST" && path =~ %r{\A/orders/(\d+)/discount\z}; return order_discount($1.to_i); end
    if m == "POST" && path =~ %r{\A/orders/(\d+)/status\z}; return order_status($1.to_i); end
    if m == "POST" && path =~ %r{\A/orders/(\d+)/pay\z}; return order_pay($1.to_i); end
    if m == "POST" && path =~ %r{\A/orders/(\d+)/delete\z}; return order_delete($1.to_i); end
    if m == "GET" && path =~ %r{\A/orders/(\d+)\z}; return order_show($1.to_i); end
    if m == "POST" && path =~ %r{\A/orders/(\d+)\z}; return order_update($1.to_i); end

    return inventory_index if m == "GET" && path == "/inventory"
    return inventory_create if m == "POST" && path == "/inventory"
    if m == "POST" && path =~ %r{\A/inventory/(\d+)/adjust\z}; return inventory_adjust($1.to_i); end
    if m == "POST" && path =~ %r{\A/inventory/(\d+)/delete\z}; return inventory_delete($1.to_i); end
    if m == "POST" && path =~ %r{\A/inventory/(\d+)\z}; return inventory_update($1.to_i); end

    return reports_index if m == "GET" && path == "/reports"

    not_found
  end

  # --- helpers ---
  def render(view, **locals)
    status = locals.delete(:status) || 200
    @page_title = locals[:title] || "Restaurant Manager"
    @active = locals[:active] || ""
    @flash = locals[:flash] || @params["_flash"]
    template = ERB.new(File.read(File.join(VIEWS, "#{view}.erb")))
    b = binding
    locals.each { |k, v| b.local_variable_set(k, v) unless b.local_variable_defined?(k) }
    @locals = locals
    content = template.result(b)
    @res.status = status
    @res.content_type = "text/html; charset=utf-8"
    @res.body = @layout.result(binding)
  end

  def redirect_to(path, flash = nil)
    path = "#{path}#{path.include?('?') ? '&' : '?'}_flash=#{CGI.escape(flash)}" if flash
    @res.status = 302
    @res["Location"] = path
    @res.body = ""
  end

  def h(str)
    ERB::Util.html_escape(str.to_s)
  end

  def money(v)
    "$#{format('%.2f', v.to_f)}"
  end

  def not_found
    render("not_found", title: "Not Found", active: "", status: 404)
  end

  def serve_static(req)
    path = File.expand_path(req.path.delete_prefix("/"), __dir__)
    pub = File.expand_path("public", __dir__)
    unless path.start_with?(pub) && File.file?(path)
      @res.status = 404
      @res.body = "Not found"
      return
    end
    @res.body = File.binread(path)
    @res.content_type = WEBrick::HTTPUtils.mime_type(File.extname(path), WEBrick::HTTPUtils::DefaultMimeTypes)
  end

  # --- dashboard ---
  def dashboard
    summary = Models::Report.summary
    recent = Models::Report.recent_orders(8)
    low_stock = Models::Inventory.low_stock
    render("dashboard", title: "Dashboard", active: "dashboard", summary: summary, recent: recent, low_stock: low_stock)
  end

  # --- menu ---
  def menu_index
    items = Models::MenuItem.all
    categories = Models::Category.all
    render("menu/index", title: "Menu", active: "menu", items: items, categories: categories)
  end

  def menu_new
    categories = Models::Category.all
    render("menu/form", title: "New Menu Item", active: "menu", item: {}, categories: categories, action: "/menu", form_title: "Add Menu Item")
  end

  def menu_create
    if @params["name"].to_s.strip.empty?
      return render("menu/form", title: "New Menu Item", active: "menu", item: @params, categories: Models::Category.all, action: "/menu", form_title: "Add Menu Item", flash: "Name is required.")
    end
    Models::MenuItem.create(@params)
    redirect_to("/menu", "Menu item created.")
  end

  def menu_edit(id)
    item = Models::MenuItem.find(id)
    return not_found unless item
    render("menu/form", title: "Edit Menu Item", active: "menu", item: item, categories: Models::Category.all, action: "/menu/#{id}", form_title: "Edit Menu Item")
  end

  def menu_update(id)
    return not_found unless Models::MenuItem.find(id)
    if @params["name"].to_s.strip.empty?
      item = @params.merge("id" => id)
      return render("menu/form", title: "Edit Menu Item", active: "menu", item: item, categories: Models::Category.all, action: "/menu/#{id}", form_title: "Edit Menu Item", flash: "Name is required.")
    end
    Models::MenuItem.update(id, @params)
    redirect_to("/menu", "Menu item updated.")
  end

  def menu_delete(id)
    Models::MenuItem.delete(id)
    redirect_to("/menu", "Menu item deleted.")
  end

  def menu_toggle(id)
    Models::MenuItem.toggle(id)
    redirect_to("/menu", "Availability updated.")
  end

  # --- categories ---
  def categories_index
    categories = Models::Category.all
    render("categories/index", title: "Categories", active: "menu", categories: categories, edit: nil)
  end

  def category_create
    return redirect_to("/categories", "Category name is required.") if @params["name"].to_s.strip.empty?
    begin
      Models::Category.create(@params)
      redirect_to("/categories", "Category created.")
    rescue SQLite3::ConstraintException
      redirect_to("/categories", "Category name already exists.")
    end
  end

  def category_update(id)
    Models::Category.update(id, @params)
    redirect_to("/categories", "Category updated.")
  end

  def category_delete(id)
    Models::Category.delete(id)
    redirect_to("/categories", "Category deleted.")
  end

  # --- tables ---
  def tables_index
    tables = Models::Table.all
    render("tables/index", title: "Tables", active: "tables", tables: tables)
  end

  def table_create
    return redirect_to("/tables", "Table name is required.") if @params["name"].to_s.strip.empty?
    begin
      Models::Table.create(@params)
      redirect_to("/tables", "Table created.")
    rescue SQLite3::ConstraintException
      redirect_to("/tables", "Table name already exists.")
    end
  end

  def table_update(id)
    Models::Table.update(id, @params)
    redirect_to("/tables", "Table updated.")
  end

  def table_delete(id)
    Models::Table.delete(id)
    redirect_to("/tables", "Table deleted.")
  end

  def table_status(id)
    Models::Table.set_status(id, @params["status"])
    redirect_to("/tables", "Table status updated.")
  end

  # --- customers ---
  def customers_index
    customers = Models::Customer.all
    render("customers/index", title: "Customers", active: "customers", customers: customers)
  end

  def customer_create
    name = @params["name"].to_s.strip
    phone = @params["phone"].to_s.strip
    return redirect_to("/customers", "Name is required.") if name.empty?
    existing = DB.get_first("SELECT * FROM customers WHERE phone = ? LIMIT 1", phone) unless phone.empty?
    existing ||= DB.get_first("SELECT * FROM customers WHERE lower(name)=lower(?) AND (phone IS NULL OR phone='') LIMIT 1", name)
    if existing
      DB.execute("UPDATE customers SET name=?, phone=?, email=?, notes=? WHERE id=?",
        name, phone, @params["email"].to_s.strip, @params["notes"].to_s.strip, existing["id"])
      return redirect_to("/customers", "Customer already existed; details updated (no duplicate).")
    end
    Models::Customer.create(@params)
    redirect_to("/customers", "Customer added.")
  end

  def customer_edit(id)
    customer = Models::Customer.find(id)
    return not_found unless customer
    render("customers/edit", title: "Edit Customer", active: "customers", customer: customer)
  end

  def customer_update(id)
    name = @params["name"].to_s.strip
    phone = @params["phone"].to_s.strip
    return redirect_to("/customers/#{id}/edit", "Name is required.") if name.empty?
    if !phone.empty?
      dup = DB.get_first("SELECT * FROM customers WHERE phone = ? AND id <> ? LIMIT 1", phone, id)
      return redirect_to("/customers/#{id}/edit", "Another customer already uses this phone number.") if dup
    end
    dup2 = DB.get_first("SELECT * FROM customers WHERE lower(name)=lower(?) AND (phone IS NULL OR phone='') AND ?='' AND id <> ? LIMIT 1", name, phone, id)
    return redirect_to("/customers/#{id}/edit", "A customer with this name already exists.") if dup2
    Models::Customer.update(id, @params)
    redirect_to("/customers", "Customer updated.")
  end

  def customer_delete(id)
    Models::Customer.delete(id)
    redirect_to("/customers", "Customer deleted.")
  end

  # --- staff ---
  def staff_index
    staff = Models::Staff.all
    render("staff/index", title: "Staff", active: "staff", staff: staff)
  end

  def staff_create
    return redirect_to("/staff", "Name is required.") if @params["name"].to_s.strip.empty?
    Models::Staff.create(@params)
    redirect_to("/staff", "Staff member added.")
  end

  def staff_edit(id)
    member = Models::Staff.find(id)
    return not_found unless member
    render("staff/edit", title: "Edit Staff", active: "staff", member: member)
  end

  def staff_update(id)
    Models::Staff.update(id, @params)
    redirect_to("/staff", "Staff updated.")
  end

  def staff_delete(id)
    Models::Staff.delete(id)
    redirect_to("/staff", "Staff removed.")
  end

  # --- reservations ---
  def reservations_index
    reservations = Models::Reservation.all
    customers = Models::Customer.all
    tables = Models::Table.all
    check_at = @params["at"].to_s.strip
    availability = nil
    if !check_at.empty?
      availability = {
        available: Models::Reservation.available_tables(check_at),
        reserved: tables.reject { |t| Models::Reservation.conflicts_for(t["id"], check_at).empty? }
      }
    end
    render("reservations/index", title: "Reservations", active: "reservations", reservations: reservations, customers: customers, tables: tables, check_at: check_at, availability: availability)
  end

  def reservation_create
    return redirect_to("/reservations", "Reservation time is required.") if @params["reserved_at"].to_s.strip.empty?
    phone = @params["customer_phone"].to_s.strip
    name = @params["customer_name"].to_s.strip
    cid, err = find_or_create_customer!(name: name, phone: phone)
    return redirect_to("/reservations", err) if err
    @params["customer_id"] = cid
    # prevent table double-booking
    if !@params["table_id"].to_s.strip.empty?
      conflicts = Models::Reservation.conflicts_for(@params["table_id"], @params["reserved_at"])
      if !conflicts.empty?
        who = conflicts.first["customer_name"] || "another reservation"
        return redirect_to("/reservations", "Selected table is not available (blocked 20 mins before to 2 hours after booking). Conflicts with #{who}.")
      end
    end
    Models::Reservation.create(@params)
    Models::Reservation.sync_table_status_for(@params["table_id"], @params["reserved_at"]) unless @params["table_id"].to_s.strip.empty?
    redirect_to("/reservations", "Reservation created. Table status updated.")
  end

  def reservation_edit(id)
    r = Models::Reservation.find(id)
    return not_found unless r
    render("reservations/edit", title: "Edit Reservation", active: "reservations", r: r, customers: Models::Customer.all, tables: Models::Table.all)
  end

  def reservation_update(id)
    phone = @params["customer_phone"].to_s.strip
    name = @params["customer_name"].to_s.strip
    cid, err = find_or_create_customer!(name: name, phone: phone)
    return redirect_to("/reservations/#{id}/edit", err) if err
    existing = Models::Reservation.find(id)
    if cid.nil?
      cid = existing ? existing["customer_id"] : nil
    end
    @params["customer_id"] = cid
    if !@params["table_id"].to_s.strip.empty?
      conflicts = Models::Reservation.conflicts_for(@params["table_id"], @params["reserved_at"], id)
      if !conflicts.empty?
        who = conflicts.first["customer_name"] || "another reservation"
        return redirect_to("/reservations/#{id}/edit", "Selected table is not available (blocked 20 mins before to 2 hours after booking). Conflicts with #{who}.")
      end
    end
    Models::Reservation.update(id, @params)
    if existing && existing["table_id"].to_s != @params["table_id"].to_s
      Models::Reservation.sync_table_status_for(existing["table_id"])
    end
    Models::Reservation.sync_table_status_for(@params["table_id"], @params["reserved_at"]) unless @params["table_id"].to_s.strip.empty?
    redirect_to("/reservations", "Reservation updated. Table status updated.")
  end

  def reservation_status(id)
    Models::Reservation.set_status(id, @params["status"])
    redirect_to("/reservations", "Reservation status updated.")
  end

  def reservation_delete(id)
    Models::Reservation.delete(id)
    redirect_to("/reservations", "Reservation deleted.")
  end

  # --- orders ---
  def orders_index
    orders = Models::Order.all
    render("orders/index", title: "Orders", active: "orders", orders: orders)
  end

  def order_new
    render("orders/new", title: "New Order", active: "orders", tables: Models::Table.all, customers: Models::Customer.all, staff: Models::Staff.active)
  end

  def order_create
    id = Models::Order.create(@params)
    redirect_to("/orders/#{id}", "Order created. Add items below.")
  end

  def order_show(id)
    order = Models::Order.find(id)
    return not_found unless order
    items = Models::Order.items(id)
    payments = Models::Order.payments(id)
    paid = Models::Order.paid_amount(id)
    menu_items = Models::MenuItem.available
    render("orders/show", title: "Order ##{id}", active: "orders", order: order, items: items, payments: payments, paid: paid, menu_items: menu_items,
      tables: Models::Table.all, customers: Models::Customer.all, staff: Models::Staff.active)
  end

  def order_update(id)
    Models::Order.update_meta(id, @params)
    redirect_to("/orders/#{id}", "Order updated.")
  end

  def order_add_item(id)
    return not_found unless Models::Order.find(id)
    if @params["menu_item_id"].to_s.strip.empty?
      return redirect_to("/orders/#{id}", "Select a menu item.")
    end
    Models::Order.add_item(id, @params["menu_item_id"], @params["quantity"], @params["notes"])
    redirect_to("/orders/#{id}", "Item added.")
  end

  def order_remove_item(order_id, item_id)
    Models::Order.remove_item(order_id, item_id)
    redirect_to("/orders/#{order_id}", "Item removed.")
  end

  def order_discount(id)
    Models::Order.set_discount(id, @params["discount"])
    redirect_to("/orders/#{id}", "Discount updated.")
  end

  def order_status(id)
    Models::Order.set_status(id, @params["status"])
    redirect_to("/orders/#{id}", "Order status updated.")
  end

  def order_pay(id)
    amt = @params["amount"].to_f
    return redirect_to("/orders/#{id}", "Enter a valid amount.") if amt <= 0
    Models::Order.add_payment(id, amt, @params["method"], @params["reference"])
    redirect_to("/orders/#{id}", "Payment recorded.")
  end

  def order_delete(id)
    Models::Order.delete(id)
    redirect_to("/orders", "Order deleted.")
  end

  # --- inventory ---
  def inventory_index
    items = Models::Inventory.all
    render("inventory/index", title: "Inventory", active: "inventory", items: items)
  end

  def inventory_create
    return redirect_to("/inventory", "Name is required.") if @params["name"].to_s.strip.empty?
    begin
      Models::Inventory.create(@params)
      redirect_to("/inventory", "Inventory item added.")
    rescue SQLite3::ConstraintException
      redirect_to("/inventory", "Item name already exists.")
    end
  end

  def inventory_update(id)
    Models::Inventory.update(id, @params)
    redirect_to("/inventory", "Inventory item updated.")
  end

  def inventory_adjust(id)
    Models::Inventory.adjust(id, @params["delta"])
    redirect_to("/inventory", "Stock adjusted.")
  end

  def inventory_delete(id)
    Models::Inventory.delete(id)
    redirect_to("/inventory", "Item deleted.")
  end

  # --- reports ---
  def reports_index
    summary = Models::Report.summary
    sales = Models::Report.sales_by_day(14)
    top = Models::Report.top_items(10)
    render("reports/index", title: "Reports", active: "reports", summary: summary, sales: sales, top: top)
  end
end

port = ENV.fetch("PORT", "4567").to_i
server = WEBrick::HTTPServer.new(Port: port, BindAddress: "0.0.0.0", AccessLog: [], Logger: WEBrick::Log.new($stderr, WEBrick::Log::INFO))
app = App.new

server.mount_proc "/" do |req, res|
  app.call(req, res)
end

trap("INT") { server.shutdown }
trap("TERM") { server.shutdown }

puts "Restaurant Management running at http://localhost:#{8080}"
server.start
