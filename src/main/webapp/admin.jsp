<%@ page import="java.sql.*" %>
    <%@ page import="com.parking.DBConnection" %>
        <%@ page contentType="text/html; charset=UTF-8" %>
            <% // ── Admin session guard ────────────────────────────────────────── if
                (session.getAttribute("adminLoggedIn")==null) {
                response.sendRedirect("admin_login.html?error=sessionexpired"); return; } String adminName=(String)
                session.getAttribute("adminName"); // ── Fetch Overview Stats ─────────────────────────────────────────
                int totalSlots=0; int availSlots=0; int bookedSlots=0; int blockedSlots=0; int checkedInNow=0; // slots
                with status='CheckedIn' int totalBookings=0; int todayBookings=0; int activeNow=0; int upcomingCount=0;
                Connection conStats=null; try { conStats=DBConnection.getConnection(); if (conStats !=null) { // Total /
                Available / Occupied / Blocked counts PreparedStatement
                sAll=conStats.prepareStatement( "SELECT status, COUNT(*) AS cnt FROM parking_slots GROUP BY status" );
                ResultSet rAll=sAll.executeQuery(); while (rAll.next()) { String st=rAll.getString("status"); int
                cnt=rAll.getInt("cnt"); totalSlots +=cnt; if ("Available".equals(st)) availSlots=cnt; if
                ("Occupied".equals(st)) bookedSlots=cnt; if ("Blocked".equals(st)) blockedSlots=cnt; if
                ("CheckedIn".equals(st)) checkedInNow=cnt; } rAll.close(); sAll.close(); // Total bookings in history
                PreparedStatement sTot=conStats.prepareStatement( "SELECT COUNT(*) FROM booking_history" ); ResultSet
                rTot=sTot.executeQuery(); if (rTot.next()) totalBookings=rTot.getInt(1); rTot.close(); sTot.close(); //
                Today's bookings PreparedStatement
                sToday=conStats.prepareStatement( "SELECT COUNT(*) FROM booking_history WHERE DATE(booked_at) = CURDATE()"
                ); ResultSet rToday=sToday.executeQuery(); if (rToday.next()) todayBookings=rToday.getInt(1);
                rToday.close(); sToday.close(); // ── Time-aware active count ── PreparedStatement
                sActiveNow=conStats.prepareStatement( "SELECT COUNT(*) FROM booking_history "
                + "WHERE checkout_time IS NULL " + "  AND payment_status != 'Failed' "
                + "  AND NOW() BETWEEN start_datetime AND end_datetime" ); ResultSet
                rActiveNow=sActiveNow.executeQuery(); if (rActiveNow.next()) activeNow=rActiveNow.getInt(1);
                rActiveNow.close(); sActiveNow.close(); // ── Upcoming count ── PreparedStatement
                sUpcoming=conStats.prepareStatement( "SELECT COUNT(*) FROM booking_history "
                + "WHERE checkout_time IS NULL " + "  AND payment_status != 'Failed' " + "  AND start_datetime > NOW()"
                ); ResultSet rUpcoming=sUpcoming.executeQuery(); if (rUpcoming.next())
                upcomingCount=rUpcoming.getInt(1); rUpcoming.close(); sUpcoming.close(); } } catch (Exception ignored)
                {} finally { try { if (conStats !=null) conStats.close(); } catch (Exception ignored) {} } // ── Current
                view parameter ─────────────────────────────────────── String view=request.getParameter("view"); String
                filter=request.getParameter("filter"); if (view==null) view="dashboard" ; if (filter==null) filter="all"
                ; // ── Success / Error messages ───────────────────────────────────── String
                msg=request.getParameter("msg"); String msgError=request.getParameter("error"); %>
                <!DOCTYPE html>
                <html lang="en">

                <head>
                    <meta charset="UTF-8">
                    <meta name="viewport" content="width=device-width, initial-scale=1.0">
                    <title>SmartPark – Admin Dashboard</title>
                    <link rel="stylesheet" href="css/style.css?v=4.1">
                    <style>
                        /* ════════════════════════════════════════
           ADMIN DASHBOARD EXTRA STYLES
           ════════════════════════════════════════ */

                        /* ── Admin navbar badge ── */
                        .admin-nav-badge {
                            background: rgba(255, 214, 0, 0.15);
                            border: 1px solid rgba(255, 214, 0, 0.4);
                            border-radius: 4px;
                            padding: 3px 10px;
                            font-size: 0.7rem;
                            font-weight: 800;
                            color: var(--yellow);
                            letter-spacing: 2px;
                            text-transform: uppercase;
                            margin-right: 4px;
                        }

                        /* ── Sidebar layout ── */
                        .admin-layout {
                            display: grid;
                            grid-template-columns: 220px 1fr;
                            min-height: calc(100vh - 64px);
                        }

                        @media (max-width: 768px) {
                            .admin-layout {
                                grid-template-columns: 1fr;
                            }

                            .admin-sidebar {
                                display: none;
                            }
                        }

                        /* ── Sidebar ── */
                        .admin-sidebar {
                            background: var(--bg2);
                            border-right: 1px solid var(--border);
                            padding: 28px 0;
                            position: sticky;
                            top: 64px;
                            height: calc(100vh - 64px);
                            overflow-y: auto;
                        }

                        .sidebar-section {
                            padding: 0 16px;
                            margin-bottom: 8px;
                        }

                        .sidebar-label {
                            font-size: 0.65rem;
                            color: var(--text-muted);
                            text-transform: uppercase;
                            letter-spacing: 2px;
                            font-weight: 700;
                            padding: 8px 12px 6px;
                        }

                        .sidebar-link {
                            display: flex;
                            align-items: center;
                            gap: 10px;
                            padding: 10px 12px;
                            border-radius: 6px;
                            color: var(--text-muted);
                            font-size: 0.88rem;
                            font-weight: 600;
                            text-decoration: none;
                            transition: all 0.2s;
                            cursor: pointer;
                            border: none;
                            background: none;
                            width: 100%;
                            text-align: left;
                        }

                        .sidebar-link:hover {
                            background: var(--bg3);
                            color: var(--text);
                        }

                        .sidebar-link.active {
                            background: rgba(255, 214, 0, 0.1);
                            color: var(--yellow);
                            border-left: 3px solid var(--yellow);
                            margin-left: -3px;
                        }

                        .sidebar-icon {
                            font-size: 1rem;
                            width: 20px;
                            text-align: center;
                        }

                        /* ── Main content ── */
                        .admin-main {
                            padding: 32px 28px;
                            background: var(--bg);
                            overflow-x: hidden;
                        }

                        /* ── Page header ── */
                        .admin-page-header {
                            display: flex;
                            align-items: center;
                            justify-content: space-between;
                            margin-bottom: 28px;
                            flex-wrap: wrap;
                            gap: 12px;
                        }

                        .admin-page-title {
                            font-size: 1.3rem;
                            font-weight: 900;
                            text-transform: uppercase;
                            letter-spacing: 2px;
                            color: var(--yellow);
                        }

                        .admin-page-sub {
                            font-size: 0.82rem;
                            color: var(--text-muted);
                            margin-top: 4px;
                        }

                        /* ── Stats grid ── */
                        .stats-grid {
                            display: grid;
                            grid-template-columns: repeat(auto-fit, minmax(160px, 1fr));
                            gap: 16px;
                            margin-bottom: 32px;
                        }

                        .stat-card {
                            background: var(--bg2);
                            border: 1px solid var(--border);
                            border-radius: 10px;
                            padding: 20px 18px;
                            transition: border-color 0.2s, transform 0.15s;
                        }

                        .stat-card:hover {
                            border-color: #444;
                            transform: translateY(-2px);
                        }

                        .stat-icon {
                            font-size: 1.6rem;
                            margin-bottom: 10px;
                        }

                        .stat-value {
                            font-size: 2rem;
                            font-weight: 900;
                            color: var(--text);
                            line-height: 1;
                            margin-bottom: 4px;
                        }

                        .stat-label {
                            font-size: 0.72rem;
                            color: var(--text-muted);
                            text-transform: uppercase;
                            letter-spacing: 1px;
                            font-weight: 700;
                        }

                        .stat-card.green {
                            border-color: rgba(0, 200, 83, 0.3);
                        }

                        .stat-card.green .stat-value {
                            color: var(--green);
                        }

                        .stat-card.red {
                            border-color: rgba(255, 61, 61, 0.3);
                        }

                        .stat-card.red .stat-value {
                            color: var(--red);
                        }

                        .stat-card.yellow {
                            border-color: rgba(255, 214, 0, 0.3);
                        }

                        .stat-card.yellow .stat-value {
                            color: var(--yellow);
                        }

                        .stat-card.orange {
                            border-color: rgba(255, 145, 0, 0.3);
                        }

                        .stat-card.orange .stat-value {
                            color: var(--orange);
                        }

                        .stat-card.blue {
                            border-color: rgba(96, 184, 255, 0.3);
                        }

                        .stat-card.blue .stat-value {
                            color: #60b8ff;
                        }

                        /* ── Section header ── */
                        .admin-section-header {
                            display: flex;
                            align-items: center;
                            justify-content: space-between;
                            margin-bottom: 16px;
                            flex-wrap: wrap;
                            gap: 10px;
                        }

                        .admin-section-title {
                            font-size: 0.95rem;
                            font-weight: 900;
                            text-transform: uppercase;
                            letter-spacing: 2px;
                            color: var(--yellow);
                        }

                        /* ── Filter tabs ── */
                        .filter-tabs {
                            display: flex;
                            gap: 8px;
                            flex-wrap: wrap;
                        }

                        .filter-tab {
                            padding: 6px 16px;
                            border-radius: 20px;
                            font-size: 0.75rem;
                            font-weight: 700;
                            letter-spacing: 0.5px;
                            text-transform: uppercase;
                            cursor: pointer;
                            border: 1.5px solid var(--border);
                            color: var(--text-muted);
                            background: transparent;
                            text-decoration: none;
                            transition: all 0.2s;
                        }

                        .filter-tab:hover {
                            border-color: #555;
                            color: var(--text);
                        }

                        .filter-tab.active {
                            border-color: var(--yellow);
                            color: var(--yellow);
                            background: rgba(255, 214, 0, 0.08);
                        }

                        /* ── Search bar ── */
                        .search-bar {
                            display: flex;
                            align-items: center;
                            gap: 10px;
                            background: var(--bg2);
                            border: 1.5px solid var(--border);
                            border-radius: 8px;
                            padding: 8px 14px;
                            margin-bottom: 16px;
                            transition: border-color 0.2s;
                        }

                        .search-bar:focus-within {
                            border-color: var(--yellow);
                        }

                        .search-bar input {
                            background: none;
                            border: none;
                            outline: none;
                            color: var(--text);
                            font-size: 0.9rem;
                            flex: 1;
                        }

                        .search-bar input::placeholder {
                            color: #444;
                        }

                        .search-icon {
                            color: var(--text-muted);
                            font-size: 0.9rem;
                        }

                        /* ── Admin table ── */
                        .admin-table {
                            width: 100%;
                            border-collapse: collapse;
                            background: var(--bg2);
                            border-radius: 10px;
                            overflow: hidden;
                            border: 1px solid var(--border);
                        }

                        .admin-table th {
                            background: var(--bg3);
                            padding: 12px 16px;
                            text-align: left;
                            font-size: 0.72rem;
                            font-weight: 800;
                            text-transform: uppercase;
                            letter-spacing: 1px;
                            color: var(--text-muted);
                            border-bottom: 1px solid var(--border);
                            white-space: nowrap;
                        }

                        .admin-table td {
                            padding: 12px 16px;
                            font-size: 0.85rem;
                            border-bottom: 1px solid var(--border);
                            vertical-align: middle;
                        }

                        .admin-table tr:last-child td {
                            border-bottom: none;
                        }

                        .admin-table tr:hover td {
                            background: var(--bg3);
                        }

                        /* ── Slot grid (admin) ── */
                        .admin-slots-grid {
                            display: grid;
                            grid-template-columns: repeat(auto-fill, minmax(130px, 1fr));
                            gap: 12px;
                            margin-top: 8px;
                        }

                        .admin-slot-card {
                            background: var(--bg2);
                            border: 1.5px solid var(--border);
                            border-radius: 10px;
                            padding: 16px 10px;
                            text-align: center;
                            position: relative;
                            transition: border-color 0.2s, transform 0.15s;
                        }

                        .admin-slot-card:hover {
                            transform: translateY(-2px);
                        }

                        .admin-slot-card.available {
                            border-color: rgba(0, 200, 83, 0.4);
                        }

                        .admin-slot-card.occupied {
                            border-color: rgba(255, 61, 61, 0.4);
                        }

                        .admin-slot-card.blocked {
                            border-color: rgba(136, 136, 136, 0.5);
                            background: rgba(0, 0, 0, 0.2);
                        }

                        .admin-slot-card.checkedin {
                            border-color: rgba(255, 145, 0, 0.5);
                        }

                        .slot-status-dot {
                            width: 8px;
                            height: 8px;
                            border-radius: 50%;
                            display: inline-block;
                            margin-right: 4px;
                        }

                        .dot-g {
                            background: var(--green);
                        }

                        .dot-r {
                            background: var(--red);
                        }

                        .dot-o {
                            background: var(--orange);
                        }

                        .dot-gray {
                            background: #555;
                        }

                        .admin-slot-id {
                            font-size: 0.8rem;
                            font-weight: 800;
                            text-transform: uppercase;
                            letter-spacing: 0.5px;
                            margin: 8px 0 4px;
                        }

                        .admin-slot-type {
                            font-size: 0.7rem;
                            color: var(--text-muted);
                            margin-bottom: 10px;
                        }

                        .admin-slot-status {
                            font-size: 0.65rem;
                            font-weight: 700;
                            text-transform: uppercase;
                            letter-spacing: 1px;
                            margin-bottom: 10px;
                            padding: 3px 8px;
                            border-radius: 10px;
                        }

                        .status-available {
                            background: rgba(0, 200, 83, 0.15);
                            color: var(--green);
                        }

                        .status-occupied {
                            background: rgba(255, 61, 61, 0.15);
                            color: var(--red);
                        }

                        .status-blocked {
                            background: rgba(136, 136, 136, 0.15);
                            color: #888;
                        }

                        .status-checkedin {
                            background: rgba(255, 145, 0, 0.15);
                            color: var(--orange);
                        }

                        .slot-actions {
                            display: flex;
                            gap: 6px;
                            justify-content: center;
                            flex-wrap: wrap;
                        }

                        /* ── Badges ── */
                        .badge-booked {
                            background: rgba(255, 214, 0, 0.12);
                            color: var(--yellow);
                        }

                        .badge-active {
                            background: rgba(0, 200, 83, 0.12);
                            color: var(--green);
                        }

                        .badge-checkedin {
                            background: rgba(255, 145, 0, 0.15);
                            color: var(--orange);
                        }

                        .badge-done {
                            background: rgba(136, 136, 136, 0.12);
                            color: #888;
                        }

                        .badge-blocked {
                            background: rgba(255, 61, 61, 0.12);
                            color: var(--red);
                        }

                        /* ── Alert banner ── */
                        .alert-banner {
                            padding: 12px 16px;
                            border-radius: 8px;
                            margin-bottom: 20px;
                            font-size: 0.88rem;
                            font-weight: 600;
                            display: flex;
                            align-items: center;
                            gap: 10px;
                        }

                        .alert-banner.success {
                            background: rgba(0, 200, 83, 0.1);
                            color: #00e676;
                            border: 1px solid rgba(0, 200, 83, 0.25);
                        }

                        .alert-banner.error {
                            background: rgba(255, 61, 61, 0.1);
                            color: #ff6b6b;
                            border: 1px solid rgba(255, 61, 61, 0.25);
                        }

                        /* ── User info chip ── */
                        .user-chip {
                            display: inline-flex;
                            align-items: center;
                            gap: 6px;
                            background: var(--bg3);
                            border: 1px solid var(--border);
                            border-radius: 20px;
                            padding: 3px 10px;
                            font-size: 0.75rem;
                            font-weight: 600;
                            color: var(--text);
                        }

                        /* ── Empty state ── */
                        .admin-empty {
                            text-align: center;
                            padding: 60px 20px;
                            color: var(--text-muted);
                        }

                        .admin-empty-icon {
                            font-size: 3rem;
                            margin-bottom: 12px;
                        }

                        .admin-empty-text {
                            font-size: 0.9rem;
                        }

                        /* ── Mobile responsive ── */
                        @media (max-width: 600px) {
                            .admin-main {
                                padding: 20px 14px;
                            }

                            .stats-grid {
                                grid-template-columns: repeat(2, 1fr);
                            }

                            .admin-table {
                                font-size: 0.78rem;
                            }

                            .admin-table th,
                            .admin-table td {
                                padding: 10px 10px;
                            }
                        }

                        /* ── Live indicator ── */
                        .live-dot {
                            display: inline-block;
                            width: 8px;
                            height: 8px;
                            background: var(--green);
                            border-radius: 50%;
                            animation: livePulse 1.5s ease-in-out infinite;
                            margin-right: 6px;
                        }

                        @keyframes livePulse {

                            0%,
                            100% {
                                opacity: 1;
                                transform: scale(1);
                            }

                            50% {
                                opacity: 0.4;
                                transform: scale(0.85);
                            }
                        }

                        /* ── Auto-refresh countdown ── */
                        .refresh-bar {
                            display: flex;
                            align-items: center;
                            gap: 8px;
                            font-size: 0.75rem;
                            color: var(--text-muted);
                        }
                    </style>
                </head>

                <body
                    style="background: linear-gradient(rgba(10, 10, 14, 0.85), rgba(10, 10, 14, 0.92)), url('images/parking-3d.jpg') center/cover fixed no-repeat; background-color: #0d0d0d;">

                    <!-- ══════════════════════════════════════════
     NAVBAR
══════════════════════════════════════════ -->
                    <nav class="navbar">
                        <div style="display:flex; align-items:center; gap:12px;">
                            <a class="brand" href="admin.jsp">SmartPark</a>
                            <span class="admin-nav-badge">🛡 Admin</span>
                        </div>
                        <div class="nav-links">
                            <span class="refresh-bar">
                                <span class="live-dot"></span>
                                Live &nbsp;|&nbsp; Welcome, <strong style="color:#fff; margin-left:4px;">
                                    <%= adminName %>
                                </strong>
                            </span>
                            <a href="AdminLoginServlet?action=logout" class="btn-nav-outline"
                                style="color:#ff6b6b !important; border-color:#ff6b6b;">→ Logout</a>
                        </div>
                    </nav>

                    <!-- ══════════════════════════════════════════
     LAYOUT (Sidebar + Main)
══════════════════════════════════════════ -->
                    <div class="admin-layout">

                        <!-- ── SIDEBAR ─────────────────────── -->
                        <aside class="admin-sidebar">
                            <div class="sidebar-section">
                                <div class="sidebar-label">Main</div>
                                <a class="sidebar-link <%= " dashboard".equals(view) ? "active" : "" %>"
                                    href="admin.jsp?view=dashboard">
                                    <span class="sidebar-icon">📊</span> Overview
                                </a>
                            </div>
                            <div class="sidebar-section">
                                <div class="sidebar-label">Management</div>
                                <a class="sidebar-link <%= " slots".equals(view) ? "active" : "" %>"
                                    href="admin.jsp?view=slots">
                                    <span class="sidebar-icon">🅿</span> Slot Management
                                </a>
                                <a class="sidebar-link <%= " bookings".equals(view) ? "active" : "" %>"
                                    href="admin.jsp?view=bookings">
                                    <span class="sidebar-icon">📋</span> Booking Management
                                </a>
                                <a class="sidebar-link <%= " checkin".equals(view) ? "active" : "" %>"
                                    href="admin.jsp?view=checkin">
                                    <span class="sidebar-icon">✅</span> Check-in / Check-out
                                </a>
                            </div>
                            <div class="sidebar-section">
                                <div class="sidebar-label">Users</div>
                                <a class="sidebar-link <%= " users".equals(view) ? "active" : "" %>"
                                    href="admin.jsp?view=users">
                                    <span class="sidebar-icon">👥</span> All Users
                                </a>
                            </div>
                            <div class="sidebar-section"
                                style="margin-top:20px; padding-top:20px; border-top:1px solid var(--border);">
                                <a class="sidebar-link" href="parking.jsp" target="_blank">
                                    <span class="sidebar-icon">🚗</span> User App
                                </a>
                            </div>
                        </aside>

                        <!-- ── MAIN CONTENT ────────────────── -->
                        <main class="admin-main">

                            <!-- Flash messages -->
                            <% if (msg !=null) { %>
                                <div class="alert-banner success">✅
                                    <%= "blocked" .equals(msg) ? "Slot blocked successfully." : "unblocked" .equals(msg)
                                        ? "Slot unblocked successfully." : "checkedin" .equals(msg)
                                        ? "Check-in recorded." : "checkedout" .equals(msg) ? "Check-out recorded."
                                        : "released" .equals(msg) ? "Slot released." : "Slot action completed." %>
                                </div>
                                <% } %>
                                    <% if (msgError !=null) { %>
                                        <div class="alert-banner error">⚠ An error occurred: <%= msgError %>
                                        </div>
                                        <% } %>


                                            <!-- ══════════════════════════════
             VIEW: DASHBOARD OVERVIEW
        ══════════════════════════════ -->
                                            <% if ("dashboard".equals(view)) { %>
                                                <div class="admin-page-header">
                                                    <div>
                                                        <div class="admin-page-title">Overview</div>
                                                        <div class="admin-page-sub">
                                                            <span class="live-dot"></span> Real-time parking statistics
                                                        </div>
                                                    </div>
                                                    <button onclick="location.reload()" class="btn btn-sm"
                                                        style="background:var(--bg2); border:1px solid var(--border); color:var(--text);">
                                                        🔄 Refresh
                                                    </button>
                                                </div>

                                                <!-- Stats Cards -->
                                                <div class="stats-grid">
                                                    <div class="stat-card">
                                                        <div class="stat-icon">🅿</div>
                                                        <div class="stat-value">
                                                            <%= totalSlots %>
                                                        </div>
                                                        <div class="stat-label">Total Slots</div>
                                                    </div>
                                                    <div class="stat-card green">
                                                        <div class="stat-icon">✅</div>
                                                        <div class="stat-value">
                                                            <%= availSlots %>
                                                        </div>
                                                        <div class="stat-label">Available</div>
                                                    </div>
                                                    <div class="stat-card red">
                                                        <div class="stat-icon">🚗</div>
                                                        <div class="stat-value">
                                                            <%= bookedSlots %>
                                                        </div>
                                                        <div class="stat-label">Booked / Occupied</div>
                                                    </div>
                                                    <div class="stat-card orange">
                                                        <div class="stat-icon">🔑</div>
                                                        <div class="stat-value">
                                                            <%= checkedInNow %>
                                                        </div>
                                                        <div class="stat-label">Checked-In Now</div>
                                                    </div>
                                                    <div class="stat-card">
                                                        <div class="stat-icon">🚫</div>
                                                        <div class="stat-value">
                                                            <%= blockedSlots %>
                                                        </div>
                                                        <div class="stat-label">Blocked Slots</div>
                                                    </div>
                                                    <div class="stat-card blue">
                                                        <div class="stat-icon">📅</div>
                                                        <div class="stat-value">
                                                            <%= todayBookings %>
                                                        </div>
                                                        <div class="stat-label">Today's Bookings</div>
                                                    </div>
                                                    <div class="stat-card green">
                                                        <div class="stat-icon">🟢</div>
                                                        <div class="stat-value">
                                                            <%= activeNow %>
                                                        </div>
                                                        <div class="stat-label">Active Right Now</div>
                                                    </div>
                                                    <div class="stat-card blue">
                                                        <div class="stat-icon">⏳</div>
                                                        <div class="stat-value">
                                                            <%= upcomingCount %>
                                                        </div>
                                                        <div class="stat-label">Upcoming Bookings</div>
                                                    </div>
                                                    <div class="stat-card yellow">
                                                        <div class="stat-icon">📊</div>
                                                        <div class="stat-value">
                                                            <%= totalBookings %>
                                                        </div>
                                                        <div class="stat-label">Total Bookings</div>
                                                    </div>
                                                </div>

                                                <!-- Quick Slot Summary -->
                                                <div style="margin-bottom:28px;">
                                                    <div class="admin-section-header">
                                                        <div class="admin-section-title">Slot Summary</div>
                                                        <a href="admin.jsp?view=slots"
                                                            class="btn btn-sm btn-outline-yellow">Manage Slots →</a>
                                                    </div>
                                                    <% Connection conSum=null; try {
                                                        conSum=DBConnection.getConnection(); if (conSum !=null) {
                                                        PreparedStatement
                                                        psSum=conSum.prepareStatement( "SELECT vehicle_type, status, COUNT(*) AS cnt "
                                                        + "FROM parking_slots GROUP BY vehicle_type, status ORDER BY vehicle_type, status"
                                                        ); ResultSet rsSum=psSum.executeQuery(); %>
                                                        <table class="admin-table">
                                                            <thead>
                                                                <tr>
                                                                    <th>Vehicle Type</th>
                                                                    <th>Status</th>
                                                                    <th>Count</th>
                                                                </tr>
                                                            </thead>
                                                            <tbody>
                                                                <% while (rsSum.next()) { String
                                                                    vt=rsSum.getString("vehicle_type"); String
                                                                    st=rsSum.getString("status"); int
                                                                    cnt=rsSum.getInt("cnt"); String
                                                                    badgeClass="Available" .equals(st) ? "badge-active"
                                                                    : "Occupied" .equals(st) ? "badge-booked"
                                                                    : "CheckedIn" .equals(st) ? "badge-checkedin"
                                                                    : "badge-done" ; %>
                                                                    <tr>
                                                                        <td>
                                                                            <%= "2W" .equals(vt) ? "🛵 2-Wheeler"
                                                                                : "🚗 4-Wheeler" %>
                                                                        </td>
                                                                        <td><span class="badge <%= badgeClass %>">
                                                                                <%= st %>
                                                                            </span></td>
                                                                        <td><strong>
                                                                                <%= cnt %>
                                                                            </strong></td>
                                                                    </tr>
                                                                    <% } rsSum.close(); psSum.close(); %>
                                                            </tbody>
                                                        </table>
                                                        <% } } catch (Exception e) { out.println("<p style='color:red;'>
                                                            Error: " + e.getMessage() + "</p>"); }
                                                            finally { try { if (conSum != null) conSum.close(); } catch
                                                            (Exception ignored) {} }
                                                            %>
                                                </div>

                                                <!-- Recent Bookings -->
                                                <div>
                                                    <div class="admin-section-header">
                                                        <div class="admin-section-title">Recent Bookings</div>
                                                        <a href="admin.jsp?view=bookings"
                                                            class="btn btn-sm btn-outline-yellow">View All →</a>
                                                    </div>
                                                    <% Connection conRecent=null; try {
                                                        conRecent=DBConnection.getConnection(); if (conRecent !=null) {
                                                        PreparedStatement
                                                        psRec=conRecent.prepareStatement( "SELECT bh.id, u.name, u.email, bh.slot_id, bh.vehicle_type, "
                                                        + "bh.days, bh.hours, bh.amount, bh.booking_date, bh.booked_at "
                                                        + "FROM booking_history bh "
                                                        + "JOIN users u ON bh.user_id = u.id "
                                                        + "ORDER BY bh.booked_at DESC LIMIT 10" ); ResultSet
                                                        rsRec=psRec.executeQuery(); %>
                                                        <table class="admin-table">
                                                            <thead>
                                                                <tr>
                                                                    <th>#</th>
                                                                    <th>User</th>
                                                                    <th>Slot</th>
                                                                    <th>Type</th>
                                                                    <th>Duration</th>
                                                                    <th>Amount</th>
                                                                    <th>Booking Date</th>
                                                                </tr>
                                                            </thead>
                                                            <tbody>
                                                                <% int rowNum=0; if (!rsRec.isBeforeFirst()) { %>
                                                                    <tr>
                                                                        <td colspan="7"
                                                                            style="text-align:center; color:var(--text-muted); padding:30px;">
                                                                            No bookings yet.</td>
                                                                    </tr>
                                                                    <% } else while (rsRec.next()) { rowNum++; String
                                                                        uName=rsRec.getString("name"); String
                                                                        uEmail=rsRec.getString("email"); int
                                                                        slotId=rsRec.getInt("slot_id"); String
                                                                        vType=rsRec.getString("vehicle_type"); int
                                                                        bDays=rsRec.getInt("days"); int
                                                                        bHours=rsRec.getInt("hours"); double
                                                                        bAmt=rsRec.getDouble("amount"); String
                                                                        bDate=rsRec.getString("booking_date"); %>
                                                                        <tr>
                                                                            <td
                                                                                style="color:var(--text-muted); font-size:0.78rem;">
                                                                                <%= rowNum %>
                                                                            </td>
                                                                            <td>
                                                                                <div
                                                                                    style="font-weight:700; font-size:0.85rem;">
                                                                                    <%= uName %>
                                                                                </div>
                                                                                <div
                                                                                    style="color:var(--text-muted); font-size:0.75rem;">
                                                                                    <%= uEmail %>
                                                                                </div>
                                                                            </td>
                                                                            <td><strong>Slot #<%= slotId %></strong>
                                                                            </td>
                                                                            <td>
                                                                                <%= "2W" .equals(vType) ? "🛵 2W"
                                                                                    : "🚗 4W" %>
                                                                            </td>
                                                                            <td style="color:#b8ffc8;">
                                                                                <%= bDays> 0 ? bDays + "d " : "" %><%=
                                                                                        bHours + "h" %>
                                                                            </td>
                                                                            <td
                                                                                style="color:var(--yellow); font-weight:700;">
                                                                                ₹<%= String.format("%.2f", bAmt) %>
                                                                            </td>
                                                                            <td
                                                                                style="color:var(--text-muted); font-size:0.78rem;">
                                                                                <%= bDate %>
                                                                            </td>
                                                                        </tr>
                                                                        <% } rsRec.close(); psRec.close(); %>
                                                            </tbody>
                                                        </table>
                                                        <% } } catch (Exception e) { out.println("<p style='color:red;'>
                                                            Error: " + e.getMessage() + "</p>"); }
                                                            finally { try { if (conRecent != null) conRecent.close(); }
                                                            catch (Exception ignored) {} }
                                                            %>
                                                </div>


                                                <!-- ══════════════════════════════
             VIEW: SLOT MANAGEMENT
        ══════════════════════════════ -->
                                                <% } else if ("slots".equals(view)) { %>
                                                    <div class="admin-page-header">
                                                        <div>
                                                            <div class="admin-page-title">Slot Management</div>
                                                            <div class="admin-page-sub">Block or unblock parking slots.
                                                                Blocked slots cannot be booked by users.</div>
                                                        </div>
                                                    </div>

                                                    <!-- 2-Wheeler Slots -->
                                                    <div style="margin-bottom:32px;">
                                                        <div class="admin-section-header">
                                                            <div class="admin-section-title">🛵 2-Wheeler Slots</div>
                                                        </div>
                                                        <div class="admin-slots-grid">
                                                            <% Connection con2WA=null; try {
                                                                con2WA=DBConnection.getConnection(); if (con2WA !=null)
                                                                { PreparedStatement
                                                                ps2A=con2WA.prepareStatement( "SELECT ps.slot_id, ps.status, ps.booked_by, u.name AS booked_by_name "
                                                                + "FROM parking_slots ps "
                                                                + "LEFT JOIN users u ON ps.booked_by = u.id "
                                                                + "WHERE ps.vehicle_type = '2W' ORDER BY ps.slot_id" );
                                                                ResultSet rs2A=ps2A.executeQuery(); while (rs2A.next())
                                                                { int sId=rs2A.getInt("slot_id"); String
                                                                sSt=rs2A.getString("status"); String
                                                                booker=rs2A.getString("booked_by_name"); String
                                                                cardCls="Available" .equals(sSt) ? "available"
                                                                : "Blocked" .equals(sSt) ? "blocked" : "CheckedIn"
                                                                .equals(sSt) ? "checkedin" : "occupied" ; String
                                                                dotCls="Available" .equals(sSt) ? "dot-g" : "Blocked"
                                                                .equals(sSt) ? "dot-gray" : "CheckedIn" .equals(sSt)
                                                                ? "dot-o" : "dot-r" ; String stBadge="Available"
                                                                .equals(sSt) ? "status-available" : "Blocked"
                                                                .equals(sSt) ? "status-blocked" : "CheckedIn"
                                                                .equals(sSt) ? "status-checkedin" : "status-occupied" ;
                                                                %>
                                                                <div class="admin-slot-card <%= cardCls %>">
                                                                    <div>🛵</div>
                                                                    <div class="admin-slot-id">Slot #<%= sId %>
                                                                    </div>
                                                                    <div class="admin-slot-type">2-Wheeler</div>
                                                                    <div class="admin-slot-status <%= stBadge %>">
                                                                        <span
                                                                            class="slot-status-dot <%= dotCls %>"></span>
                                                                        <%= sSt %>
                                                                    </div>
                                                                    <% if (booker !=null) { %>
                                                                        <div
                                                                            style="font-size:0.65rem; color:#888; margin-bottom:8px;">
                                                                            <%= booker %>
                                                                        </div>
                                                                        <% } %>
                                                                            <div class="slot-actions">
                                                                                <% if ("Blocked".equals(sSt)) { %>
                                                                                    <form action="AdminActionServlet"
                                                                                        method="post"
                                                                                        style="display:inline;">
                                                                                        <input type="hidden"
                                                                                            name="action"
                                                                                            value="unblock">
                                                                                        <input type="hidden"
                                                                                            name="slotId"
                                                                                            value="<%= sId %>">
                                                                                        <button
                                                                                            class="btn btn-sm btn-green">Unblock</button>
                                                                                    </form>
                                                                                    <% } else if
                                                                                        ("Available".equals(sSt)) { %>
                                                                                        <form
                                                                                            action="AdminActionServlet"
                                                                                            method="post"
                                                                                            style="display:inline;">
                                                                                            <input type="hidden"
                                                                                                name="action"
                                                                                                value="block">
                                                                                            <input type="hidden"
                                                                                                name="slotId"
                                                                                                value="<%= sId %>">
                                                                                            <button
                                                                                                class="btn btn-sm btn-red">Block</button>
                                                                                        </form>
                                                                                        <% } else if
                                                                                            ("Occupied".equals(sSt)) {
                                                                                            %>
                                                                                            <form
                                                                                                action="AdminActionServlet"
                                                                                                method="post"
                                                                                                style="display:inline;">
                                                                                                <input type="hidden"
                                                                                                    name="action"
                                                                                                    value="adminRelease">
                                                                                                <input type="hidden"
                                                                                                    name="slotId"
                                                                                                    value="<%= sId %>">
                                                                                                <button
                                                                                                    class="btn btn-sm"
                                                                                                    style="background:var(--orange); color:#fff; padding:6px 12px; font-size:0.7rem;">Release</button>
                                                                                            </form>
                                                                                            <% } else if
                                                                                                ("CheckedIn".equals(sSt))
                                                                                                { %>
                                                                                                <form
                                                                                                    action="AdminActionServlet"
                                                                                                    method="post"
                                                                                                    style="display:inline;">
                                                                                                    <input type="hidden"
                                                                                                        name="action"
                                                                                                        value="checkout">
                                                                                                    <input type="hidden"
                                                                                                        name="slotId"
                                                                                                        value="<%= sId %>">
                                                                                                    <button
                                                                                                        class="btn btn-sm"
                                                                                                        style="background:var(--orange); color:#fff; padding:6px 12px; font-size:0.7rem;">Check-out</button>
                                                                                                </form>
                                                                                                <% } %>
                                                                            </div>
                                                                </div>
                                                                <% } rs2A.close(); ps2A.close(); } } catch (Exception e)
                                                                    { out.println("<p style='color:red;'>Error: " +
                                                                    e.getMessage() + "</p>"); }
                                                                    finally { try { if (con2WA != null) con2WA.close();
                                                                    } catch (Exception ignored) {} }
                                                                    %>
                                                        </div>
                                                    </div>

                                                    <!-- 4-Wheeler Slots -->
                                                    <div>
                                                        <div class="admin-section-header">
                                                            <div class="admin-section-title">🚗 4-Wheeler Slots</div>
                                                        </div>
                                                        <div class="admin-slots-grid">
                                                            <% Connection con4WA=null; try {
                                                                con4WA=DBConnection.getConnection(); if (con4WA !=null)
                                                                { PreparedStatement
                                                                ps4A=con4WA.prepareStatement( "SELECT ps.slot_id, ps.status, ps.booked_by, u.name AS booked_by_name "
                                                                + "FROM parking_slots ps "
                                                                + "LEFT JOIN users u ON ps.booked_by = u.id "
                                                                + "WHERE ps.vehicle_type = '4W' ORDER BY ps.slot_id" );
                                                                ResultSet rs4A=ps4A.executeQuery(); while (rs4A.next())
                                                                { int sId=rs4A.getInt("slot_id"); String
                                                                sSt=rs4A.getString("status"); String
                                                                booker=rs4A.getString("booked_by_name"); String
                                                                cardCls="Available" .equals(sSt) ? "available"
                                                                : "Blocked" .equals(sSt) ? "blocked" : "CheckedIn"
                                                                .equals(sSt) ? "checkedin" : "occupied" ; String
                                                                dotCls="Available" .equals(sSt) ? "dot-g" : "Blocked"
                                                                .equals(sSt) ? "dot-gray" : "CheckedIn" .equals(sSt)
                                                                ? "dot-o" : "dot-r" ; String stBadge="Available"
                                                                .equals(sSt) ? "status-available" : "Blocked"
                                                                .equals(sSt) ? "status-blocked" : "CheckedIn"
                                                                .equals(sSt) ? "status-checkedin" : "status-occupied" ;
                                                                %>
                                                                <div class="admin-slot-card <%= cardCls %>">
                                                                    <div>🚗</div>
                                                                    <div class="admin-slot-id">Slot #<%= sId %>
                                                                    </div>
                                                                    <div class="admin-slot-type">4-Wheeler</div>
                                                                    <div class="admin-slot-status <%= stBadge %>">
                                                                        <span
                                                                            class="slot-status-dot <%= dotCls %>"></span>
                                                                        <%= sSt %>
                                                                    </div>
                                                                    <% if (booker !=null) { %>
                                                                        <div
                                                                            style="font-size:0.65rem; color:#888; margin-bottom:8px;">
                                                                            <%= booker %>
                                                                        </div>
                                                                        <% } %>
                                                                            <div class="slot-actions">
                                                                                <% if ("Blocked".equals(sSt)) { %>
                                                                                    <form action="AdminActionServlet"
                                                                                        method="post"
                                                                                        style="display:inline;">
                                                                                        <input type="hidden"
                                                                                            name="action"
                                                                                            value="unblock">
                                                                                        <input type="hidden"
                                                                                            name="slotId"
                                                                                            value="<%= sId %>">
                                                                                        <button
                                                                                            class="btn btn-sm btn-green">Unblock</button>
                                                                                    </form>
                                                                                    <% } else if
                                                                                        ("Available".equals(sSt)) { %>
                                                                                        <form
                                                                                            action="AdminActionServlet"
                                                                                            method="post"
                                                                                            style="display:inline;">
                                                                                            <input type="hidden"
                                                                                                name="action"
                                                                                                value="block">
                                                                                            <input type="hidden"
                                                                                                name="slotId"
                                                                                                value="<%= sId %>">
                                                                                            <button
                                                                                                class="btn btn-sm btn-red">Block</button>
                                                                                        </form>
                                                                                        <% } else if
                                                                                            ("Occupied".equals(sSt)) {
                                                                                            %>
                                                                                            <form
                                                                                                action="AdminActionServlet"
                                                                                                method="post"
                                                                                                style="display:inline;">
                                                                                                <input type="hidden"
                                                                                                    name="action"
                                                                                                    value="adminRelease">
                                                                                                <input type="hidden"
                                                                                                    name="slotId"
                                                                                                    value="<%= sId %>">
                                                                                                <button
                                                                                                    class="btn btn-sm"
                                                                                                    style="background:var(--orange); color:#fff; padding:6px 12px; font-size:0.7rem;">Release</button>
                                                                                            </form>
                                                                                            <% } else if
                                                                                                ("CheckedIn".equals(sSt))
                                                                                                { %>
                                                                                                <form
                                                                                                    action="AdminActionServlet"
                                                                                                    method="post"
                                                                                                    style="display:inline;">
                                                                                                    <input type="hidden"
                                                                                                        name="action"
                                                                                                        value="checkout">
                                                                                                    <input type="hidden"
                                                                                                        name="slotId"
                                                                                                        value="<%= sId %>">
                                                                                                    <button
                                                                                                        class="btn btn-sm"
                                                                                                        style="background:var(--orange); color:#fff; padding:6px 12px; font-size:0.7rem;">Check-out</button>
                                                                                                </form>
                                                                                                <% } %>
                                                                            </div>
                                                                </div>
                                                                <% } rs4A.close(); ps4A.close(); } } catch (Exception e)
                                                                    { out.println("<p style='color:red;'>Error: " +
                                                                    e.getMessage() + "</p>"); }
                                                                    finally { try { if (con4WA != null) con4WA.close();
                                                                    } catch (Exception ignored) {} }
                                                                    %>
                                                        </div>
                                                    </div>


                                                    <!-- ══════════════════════════════
             VIEW: BOOKING MANAGEMENT
        ══════════════════════════════ -->
                                                    <% } else if ("bookings".equals(view)) { %>
                                                        <div class="admin-page-header">
                                                            <div>
                                                                <div class="admin-page-title">Booking Management</div>
                                                                <div class="admin-page-sub">View and manage all user
                                                                    bookings.</div>
                                                            </div>
                                                        </div>

                                                        <!-- Filter tabs -->
                                                        <div class="filter-tabs" style="margin-bottom:16px;">
                                                            <a class="filter-tab <%= " all".equals(filter) ? "active"
                                                                : "" %>"
                                                                href="admin.jsp?view=bookings&filter=all">All</a>
                                                            <a class="filter-tab <%= " active".equals(filter) ? "active"
                                                                : "" %>"
                                                                href="admin.jsp?view=bookings&filter=active">🟢 Active
                                                                Now</a>
                                                            <a class="filter-tab <%= " upcoming".equals(filter)
                                                                ? "active" : "" %>"
                                                                href="admin.jsp?view=bookings&filter=upcoming">⏳
                                                                Upcoming</a>
                                                            <a class="filter-tab <%= " completed".equals(filter)
                                                                ? "active" : "" %>"
                                                                href="admin.jsp?view=bookings&filter=completed">✅
                                                                Completed</a>
                                                            <a class="filter-tab <%= " checkedin".equals(filter)
                                                                ? "active" : "" %>"
                                                                href="admin.jsp?view=bookings&filter=checkedin">🔵
                                                                Checked-In</a>
                                                            <a class="filter-tab <%= " today".equals(filter) ? "active"
                                                                : "" %>"
                                                                href="admin.jsp?view=bookings&filter=today">📅 Today</a>
                                                        </div>

                                                        <!-- Search box -->
                                                        <div class="search-bar">
                                                            <span class="search-icon">🔍</span>
                                                            <input type="text" id="bookingSearch"
                                                                placeholder="Search by user name, email or slot number..."
                                                                oninput="filterBookingTable(this.value)">
                                                        </div>

                                                        <% // Determine SQL based on filter String bookingSQL="" ; if
                                                            ("active".equals(filter)) {
                                                            bookingSQL="SELECT bh.id, u.name, u.email, bh.slot_id, bh.vehicle_type, "
                                                            + "bh.days, bh.hours, bh.amount, bh.booking_date, bh.booked_at, "
                                                            + "bh.start_datetime, bh.end_datetime, "
                                                            + "'Active' AS slot_status, bh.checkin_time, bh.checkout_time, "
                                                            + "bh.payment_status, bh.booking_status "
                                                            + "FROM booking_history bh "
                                                            + "JOIN users u ON bh.user_id = u.id "
                                                            + "WHERE bh.checkout_time IS NULL "
                                                            + "  AND bh.payment_status != 'Failed' "
                                                            + "  AND NOW() BETWEEN bh.start_datetime AND bh.end_datetime "
                                                            + "ORDER BY bh.start_datetime" ; } else if
                                                            ("upcoming".equals(filter)) {
                                                            bookingSQL="SELECT bh.id, u.name, u.email, bh.slot_id, bh.vehicle_type, "
                                                            + "bh.days, bh.hours, bh.amount, bh.booking_date, bh.booked_at, "
                                                            + "bh.start_datetime, bh.end_datetime, "
                                                            + "'Upcoming' AS slot_status, bh.checkin_time, bh.checkout_time, "
                                                            + "bh.payment_status, bh.booking_status "
                                                            + "FROM booking_history bh "
                                                            + "JOIN users u ON bh.user_id = u.id "
                                                            + "WHERE bh.checkout_time IS NULL "
                                                            + "  AND bh.payment_status != 'Failed' "
                                                            + "  AND bh.start_datetime > NOW() "
                                                            + "ORDER BY bh.start_datetime" ; } else if
                                                            ("completed".equals(filter)) {
                                                            bookingSQL="SELECT bh.id, u.name, u.email, bh.slot_id, bh.vehicle_type, "
                                                            + "bh.days, bh.hours, bh.amount, bh.booking_date, bh.booked_at, "
                                                            + "bh.start_datetime, bh.end_datetime, "
                                                            + "'Completed' AS slot_status, bh.checkin_time, bh.checkout_time, "
                                                            + "bh.payment_status, bh.booking_status "
                                                            + "FROM booking_history bh "
                                                            + "JOIN users u ON bh.user_id = u.id "
                                                            + "WHERE bh.checkout_time IS NOT NULL "
                                                            + "   OR bh.end_datetime < NOW() "
                                                            + "ORDER BY COALESCE(bh.checkout_time, bh.end_datetime) DESC "
                                                            + "LIMIT 200" ; } else if ("checkedin".equals(filter)) {
                                                            bookingSQL="SELECT bh.id, u.name, u.email, bh.slot_id, bh.vehicle_type, "
                                                            + "bh.days, bh.hours, bh.amount, bh.booking_date, bh.booked_at, "
                                                            + "ps.status AS slot_status, bh.checkin_time, bh.checkout_time "
                                                            + "FROM booking_history bh "
                                                            + "JOIN users u ON bh.user_id = u.id "
                                                            + "JOIN parking_slots ps ON bh.slot_id = ps.slot_id "
                                                            + "WHERE ps.status = 'CheckedIn' ORDER BY bh.booked_at DESC"
                                                            ; } else if ("today".equals(filter)) {
                                                            bookingSQL="SELECT bh.id, u.name, u.email, bh.slot_id, bh.vehicle_type, "
                                                            + "bh.days, bh.hours, bh.amount, bh.booking_date, bh.booked_at, "
                                                            + "ps.status AS slot_status, bh.checkin_time, bh.checkout_time "
                                                            + "FROM booking_history bh "
                                                            + "JOIN users u ON bh.user_id = u.id "
                                                            + "JOIN parking_slots ps ON bh.slot_id = ps.slot_id "
                                                            + "WHERE DATE(bh.booked_at) = CURDATE() ORDER BY bh.booked_at DESC"
                                                            ; } else { // all — latest 200
                                                            bookingSQL="SELECT bh.id, u.name, u.email, bh.slot_id, bh.vehicle_type, "
                                                            + "bh.days, bh.hours, bh.amount, bh.booking_date, bh.booked_at, "
                                                            + "ps.status AS slot_status, bh.checkin_time, bh.checkout_time "
                                                            + "FROM booking_history bh "
                                                            + "JOIN users u ON bh.user_id = u.id "
                                                            + "LEFT JOIN parking_slots ps ON bh.slot_id = ps.slot_id "
                                                            + "ORDER BY bh.booked_at DESC LIMIT 200" ; } Connection
                                                            conBk=null; try { conBk=DBConnection.getConnection(); if
                                                            (conBk !=null) { PreparedStatement
                                                            psBk=conBk.prepareStatement(bookingSQL); ResultSet
                                                            rsBk=psBk.executeQuery(); %>
                                                            <table class="admin-table" id="bookingTable">
                                                                <thead>
                                                                    <tr>
                                                                        <th>#ID</th>
                                                                        <th>User</th>
                                                                        <th>Slot</th>
                                                                        <th>Type</th>
                                                                        <th>Duration</th>
                                                                        <th>Amount</th>
                                                                        <th>Booking Date</th>
                                                                        <th>Status</th>
                                                                        <th>Check-in</th>
                                                                        <th>Check-out</th>
                                                                    </tr>
                                                                </thead>
                                                                <tbody id="bookingTableBody">
                                                                    <% if (!rsBk.isBeforeFirst()) { %>
                                                                        <tr>
                                                                            <td colspan="10"
                                                                                style="text-align:center; color:var(--text-muted); padding:40px;">
                                                                                No bookings found for this filter.</td>
                                                                        </tr>
                                                                        <% } else while (rsBk.next()) { int
                                                                            bId=rsBk.getInt("id"); String
                                                                            uName=rsBk.getString("name"); String
                                                                            uEmail=rsBk.getString("email"); int
                                                                            slotId=rsBk.getInt("slot_id"); String
                                                                            vType=rsBk.getString("vehicle_type"); int
                                                                            bDays=rsBk.getInt("days"); int
                                                                            bHours=rsBk.getInt("hours"); double
                                                                            bAmt=rsBk.getDouble("amount"); String
                                                                            bDate=rsBk.getString("booking_date"); String
                                                                            slotSt=rsBk.getString("slot_status"); String
                                                                            ciTime=rsBk.getString("checkin_time");
                                                                            String
                                                                            coTime=rsBk.getString("checkout_time"); if
                                                                            (slotSt==null) slotSt="Done" ; String
                                                                            stBadge="Occupied" .equals(slotSt)
                                                                            ? "badge-booked" : "CheckedIn"
                                                                            .equals(slotSt) ? "badge-checkedin"
                                                                            : "Available" .equals(slotSt) ? "badge-done"
                                                                            : "badge-done" ; %>
                                                                            <tr>
                                                                                <td
                                                                                    style="color:var(--text-muted); font-size:0.75rem;">
                                                                                    #<%= bId %>
                                                                                </td>
                                                                                <td>
                                                                                    <div style="font-weight:700;">
                                                                                        <%= uName %>
                                                                                    </div>
                                                                                    <div
                                                                                        style="color:var(--text-muted); font-size:0.72rem;">
                                                                                        <%= uEmail %>
                                                                                    </div>
                                                                                </td>
                                                                                <td><strong>Slot #<%= slotId %></strong>
                                                                                </td>
                                                                                <td>
                                                                                    <%= "2W" .equals(vType) ? "🛵 2W"
                                                                                        : "🚗 4W" %>
                                                                                </td>
                                                                                <td
                                                                                    style="color:#b8ffc8; font-size:0.8rem;">
                                                                                    <%= bDays> 0 ? bDays + "d " : "" %>
                                                                                        <%= bHours + "h" %>
                                                                                </td>
                                                                                <td
                                                                                    style="color:var(--yellow); font-weight:700;">
                                                                                    ₹<%= String.format("%.2f", bAmt) %>
                                                                                </td>
                                                                                <td
                                                                                    style="color:var(--text-muted); font-size:0.78rem;">
                                                                                    <%= bDate !=null ? bDate : "—" %>
                                                                                </td>
                                                                                <td>
                                                                                    <span class="badge <%= stBadge %>">
                                                                                        <%= "Occupied" .equals(slotSt)
                                                                                            ? "Booked" : "CheckedIn"
                                                                                            .equals(slotSt)
                                                                                            ? "Checked-In" : "Available"
                                                                                            .equals(slotSt)
                                                                                            ? "Completed" : slotSt %>
                                                                                    </span>
                                                                                </td>
                                                                                <td
                                                                                    style="font-size:0.75rem; color:#60b8ff;">
                                                                                    <%= ciTime !=null ?
                                                                                        ciTime.substring(0,
                                                                                        Math.min(ciTime.length(), 16))
                                                                                        : "—" %>
                                                                                </td>
                                                                                <td
                                                                                    style="font-size:0.75rem; color:#ff9d60;">
                                                                                    <%= coTime !=null ?
                                                                                        coTime.substring(0,
                                                                                        Math.min(coTime.length(), 16))
                                                                                        : "—" %>
                                                                                </td>
                                                                            </tr>
                                                                            <% } rsBk.close(); psBk.close(); %>
                                                                </tbody>
                                                            </table>
                                                            <% } } catch (Exception e) { out.println("<p
                                                                style='color:red;'>Error loading bookings: " +
                                                                e.getMessage() + "</p>"); }
                                                                finally { try { if (conBk != null) conBk.close(); }
                                                                catch (Exception ignored) {} }
                                                                %>


                                                                <!-- ══════════════════════════════
             VIEW: CHECK-IN / CHECK-OUT
        ══════════════════════════════ -->
                                                                <% } else if ("checkin".equals(view)) { %>
                                                                    <div class="admin-page-header">
                                                                        <div>
                                                                            <div class="admin-page-title">Check-in /
                                                                                Check-out</div>
                                                                            <div class="admin-page-sub">Manage vehicle
                                                                                arrivals and departures in real time.
                                                                            </div>
                                                                        </div>
                                                                    </div>

                                                                    <!-- Search box -->
                                                                    <div class="search-bar">
                                                                        <span class="search-icon">🔍</span>
                                                                        <input type="text" id="checkinSearch"
                                                                            placeholder="Search by user name, email or slot..."
                                                                            oninput="filterCheckinTable(this.value)">
                                                                    </div>

                                                                    <% Connection conCI=null; try {
                                                                        conCI=DBConnection.getConnection(); if (conCI
                                                                        !=null) { // Show all currently booked or
                                                                        checked-in slots with user info
                                                                        PreparedStatement
                                                                        psCI=conCI.prepareStatement( "SELECT bh.slot_id, ps.vehicle_type, "
                                                                        + "  CASE "
                                                                        + "    WHEN ps.status = 'CheckedIn' THEN 'CheckedIn' "
                                                                        + "    ELSE 'Occupied' " + "  END AS status, "
                                                                        + "u.name AS user_name, u.email AS user_email, "
                                                                        + "bh.id AS bh_id, bh.days, bh.hours, bh.amount, "
                                                                        + "bh.booking_date, bh.booked_at, bh.checkin_time, bh.checkout_time, "
                                                                        + "bh.start_datetime, bh.end_datetime "
                                                                        + "FROM booking_history bh "
                                                                        + "JOIN users u ON bh.user_id = u.id "
                                                                        + "JOIN parking_slots ps ON bh.slot_id = ps.slot_id "
                                                                        + "WHERE bh.checkout_time IS NULL "
                                                                        + "  AND bh.payment_status != 'Failed' "
                                                                        + "  AND NOW() BETWEEN bh.start_datetime AND bh.end_datetime "
                                                                        + "ORDER BY ps.status DESC, bh.slot_id" );
                                                                        ResultSet rsCI=psCI.executeQuery(); %>
                                                                        <table class="admin-table" id="checkinTable">
                                                                            <thead>
                                                                                <tr>
                                                                                    <th>Slot</th>
                                                                                    <th>Type</th>
                                                                                    <th>User</th>
                                                                                    <th>Booking Date</th>
                                                                                    <th>Duration</th>
                                                                                    <th>Amount</th>
                                                                                    <th>Status</th>
                                                                                    <th>Check-in Time</th>
                                                                                    <th>Check-out Time</th>
                                                                                    <th>Action</th>
                                                                                </tr>
                                                                            </thead>
                                                                            <tbody id="checkinTableBody">
                                                                                <% if (!rsCI.isBeforeFirst()) { %>
                                                                                    <tr>
                                                                                        <td colspan="10"
                                                                                            style="text-align:center; color:var(--text-muted); padding:40px;">
                                                                                            No active bookings right
                                                                                            now. 🎉</td>
                                                                                    </tr>
                                                                                    <% } else while (rsCI.next()) { int
                                                                                        ciSlot=rsCI.getInt("slot_id");
                                                                                        String
                                                                                        ciVType=rsCI.getString("vehicle_type");
                                                                                        String
                                                                                        ciSt=rsCI.getString("status");
                                                                                        String
                                                                                        ciUName=rsCI.getString("user_name");
                                                                                        String
                                                                                        ciEmail=rsCI.getString("user_email");
                                                                                        int ciDays=rsCI.getInt("days");
                                                                                        int
                                                                                        ciHours=rsCI.getInt("hours");
                                                                                        double
                                                                                        ciAmt=rsCI.getDouble("amount");
                                                                                        String
                                                                                        ciDate=rsCI.getString("booking_date");
                                                                                        String
                                                                                        ciCITime=rsCI.getString("checkin_time");
                                                                                        String
                                                                                        ciCOTime=rsCI.getString("checkout_time");
                                                                                        %>
                                                                                        <tr>
                                                                                            <td><strong>Slot #<%= ciSlot
                                                                                                        %></strong></td>
                                                                                            <td>
                                                                                                <%= "2W"
                                                                                                    .equals(ciVType)
                                                                                                    ? "🛵 2W" : "🚗 4W"
                                                                                                    %>
                                                                                            </td>
                                                                                            <td>
                                                                                                <div
                                                                                                    style="font-weight:700;">
                                                                                                    <%= ciUName !=null ?
                                                                                                        ciUName : "—" %>
                                                                                                </div>
                                                                                                <div
                                                                                                    style="color:var(--text-muted); font-size:0.72rem;">
                                                                                                    <%= ciEmail !=null ?
                                                                                                        ciEmail : "" %>
                                                                                                </div>
                                                                                            </td>
                                                                                            <td
                                                                                                style="color:var(--text-muted); font-size:0.78rem;">
                                                                                                <%= ciDate !=null ?
                                                                                                    ciDate : "—" %>
                                                                                            </td>
                                                                                            <td style="color:#b8ffc8;">
                                                                                                <%= ciDays> 0 ? ciDays +
                                                                                                    "d " : "" %><%=
                                                                                                        ciHours + "h" %>
                                                                                            </td>
                                                                                            <td
                                                                                                style="color:var(--yellow); font-weight:700;">
                                                                                                ₹<%= String.format("%.2f",
                                                                                                    ciAmt) %>
                                                                                            </td>
                                                                                            <td>
                                                                                                <% if
                                                                                                    ("CheckedIn".equals(ciSt))
                                                                                                    { %>
                                                                                                    <span
                                                                                                        class="badge badge-checkedin">Checked-In</span>
                                                                                                    <% } else { %>
                                                                                                        <span
                                                                                                            class="badge badge-booked">Booked</span>
                                                                                                        <% } %>
                                                                                            </td>
                                                                                            <td
                                                                                                style="font-size:0.75rem; color:#60b8ff;">
                                                                                                <%= ciCITime !=null ?
                                                                                                    ciCITime.substring(0,
                                                                                                    Math.min(ciCITime.length(),
                                                                                                    16)) : "—" %>
                                                                                            </td>
                                                                                            <td
                                                                                                style="font-size:0.75rem; color:#ff9d60;">
                                                                                                <%= ciCOTime !=null ?
                                                                                                    ciCOTime.substring(0,
                                                                                                    Math.min(ciCOTime.length(),
                                                                                                    16)) : "—" %>
                                                                                            </td>
                                                                                            <td>
                                                                                                <div
                                                                                                    style="display:flex; gap:6px; flex-wrap:wrap;">
                                                                                                    <% if
                                                                                                        ("Occupied".equals(ciSt))
                                                                                                        { %>
                                                                                                        <!-- Show Check-in button -->
                                                                                                        <form
                                                                                                            action="AdminActionServlet"
                                                                                                            method="post"
                                                                                                            style="display:inline;">
                                                                                                            <input
                                                                                                                type="hidden"
                                                                                                                name="action"
                                                                                                                value="checkin">
                                                                                                            <input
                                                                                                                type="hidden"
                                                                                                                name="slotId"
                                                                                                                value="<%= ciSlot %>">
                                                                                                            <button
                                                                                                                class="btn btn-sm btn-green">✔
                                                                                                                Check-in</button>
                                                                                                        </form>
                                                                                                        <% } else if
                                                                                                            ("CheckedIn".equals(ciSt))
                                                                                                            { %>
                                                                                                            <!-- Show Check-out button -->
                                                                                                            <form
                                                                                                                action="AdminActionServlet"
                                                                                                                method="post"
                                                                                                                style="display:inline;">
                                                                                                                <input
                                                                                                                    type="hidden"
                                                                                                                    name="action"
                                                                                                                    value="checkout">
                                                                                                                <input
                                                                                                                    type="hidden"
                                                                                                                    name="slotId"
                                                                                                                    value="<%= ciSlot %>">
                                                                                                                <button
                                                                                                                    class="btn btn-sm"
                                                                                                                    style="background:var(--orange); color:#fff; padding:6px 12px; font-size:0.75rem;">
                                                                                                                    🚪
                                                                                                                    Check-out
                                                                                                                </button>
                                                                                                            </form>
                                                                                                            <% } %>
                                                                                                </div>
                                                                                            </td>
                                                                                        </tr>
                                                                                        <% } rsCI.close(); psCI.close();
                                                                                            %>
                                                                            </tbody>
                                                                        </table>
                                                                        <% } } catch (Exception e) { out.println("<p
                                                                            style='color:red;'>Error: " + e.getMessage()
                                                                            + "</p>"); }
                                                                            finally { try { if (conCI != null)
                                                                            conCI.close(); } catch (Exception ignored)
                                                                            {} }
                                                                            %>


                                                                            <!-- ══════════════════════════════
             VIEW: ALL USERS
        ══════════════════════════════ -->
                                                                            <% } else if ("users".equals(view)) { %>
                                                                                <div class="admin-page-header">
                                                                                    <div>
                                                                                        <div class="admin-page-title">
                                                                                            All Users</div>
                                                                                        <div class="admin-page-sub">
                                                                                            Registered user accounts and
                                                                                            their booking activity.
                                                                                        </div>
                                                                                    </div>
                                                                                </div>

                                                                                <!-- Search box -->
                                                                                <div class="search-bar">
                                                                                    <span class="search-icon">🔍</span>
                                                                                    <input type="text" id="userSearch"
                                                                                        placeholder="Search by name or email..."
                                                                                        oninput="filterUserTable(this.value)">
                                                                                </div>

                                                                                <% Connection conUsers=null; try {
                                                                                    conUsers=DBConnection.getConnection();
                                                                                    if (conUsers !=null) {
                                                                                    PreparedStatement
                                                                                    psUsers=conUsers.prepareStatement( "SELECT u.id, u.name, u.email, "
                                                                                    + "COUNT(bh.id) AS total_bookings, "
                                                                                    + "SUM(bh.amount) AS total_spent, "
                                                                                    + "MAX(bh.booked_at) AS last_booking "
                                                                                    + "FROM users u "
                                                                                    + "LEFT JOIN booking_history bh ON u.id = bh.user_id "
                                                                                    + "GROUP BY u.id ORDER BY u.id DESC"
                                                                                    ); ResultSet
                                                                                    rsUsers=psUsers.executeQuery(); %>
                                                                                    <table class="admin-table"
                                                                                        id="userTable">
                                                                                        <thead>
                                                                                            <tr>
                                                                                                <th>#</th>
                                                                                                <th>Name</th>
                                                                                                <th>Email</th>
                                                                                                <th>Total Bookings</th>
                                                                                                <th>Total Spent</th>
                                                                                                <th>Last Booking</th>
                                                                                                <th>Status</th>
                                                                                            </tr>
                                                                                        </thead>
                                                                                        <tbody id="userTableBody">
                                                                                            <% if
                                                                                                (!rsUsers.isBeforeFirst())
                                                                                                { %>
                                                                                                <tr>
                                                                                                    <td colspan="7"
                                                                                                        style="text-align:center; color:var(--text-muted); padding:40px;">
                                                                                                        No users yet.
                                                                                                    </td>
                                                                                                </tr>
                                                                                                <% } else while
                                                                                                    (rsUsers.next()) {
                                                                                                    int
                                                                                                    uId=rsUsers.getInt("id");
                                                                                                    String
                                                                                                    uName=rsUsers.getString("name");
                                                                                                    String
                                                                                                    uEmail=rsUsers.getString("email");
                                                                                                    int
                                                                                                    uBk=rsUsers.getInt("total_bookings");
                                                                                                    double
                                                                                                    uSpent=rsUsers.getDouble("total_spent");
                                                                                                    String
                                                                                                    uLast=rsUsers.getString("last_booking");
                                                                                                    %>
                                                                                                    <tr>
                                                                                                        <td
                                                                                                            style="color:var(--text-muted);">
                                                                                                            #<%= uId %>
                                                                                                        </td>
                                                                                                        <td><strong>
                                                                                                                <%= uName
                                                                                                                    %>
                                                                                                            </strong>
                                                                                                        </td>
                                                                                                        <td
                                                                                                            style="color:var(--text-muted); font-size:0.82rem;">
                                                                                                            <%= uEmail
                                                                                                                %>
                                                                                                        </td>
                                                                                                        <td
                                                                                                            style="color:#b8ffc8; font-weight:700;">
                                                                                                            <%= uBk %>
                                                                                                        </td>
                                                                                                        <td
                                                                                                            style="color:var(--yellow); font-weight:700;">
                                                                                                            <%= uSpent>
                                                                                                                0 ? "₹"
                                                                                                                +
                                                                                                                String.format("%.2f",
                                                                                                                uSpent)
                                                                                                                : "—" %>
                                                                                                        </td>
                                                                                                        <td
                                                                                                            style="color:var(--text-muted); font-size:0.78rem;">
                                                                                                            <%= uLast
                                                                                                                !=null ?
                                                                                                                uLast.substring(0,
                                                                                                                Math.min(uLast.length(),
                                                                                                                16))
                                                                                                                : "Never"
                                                                                                                %>
                                                                                                        </td>
                                                                                                        <td><span
                                                                                                                class="badge badge-active">Active</span>
                                                                                                        </td>
                                                                                                    </tr>
                                                                                                    <% } rsUsers.close();
                                                                                                        psUsers.close();
                                                                                                        %>
                                                                                        </tbody>
                                                                                    </table>
                                                                                    <% } } catch (Exception e) {
                                                                                        out.println("<p
                                                                                        style='color:red;'>Error: " +
                                                                                        e.getMessage() + "</p>"); }
                                                                                        finally { try { if (conUsers !=
                                                                                        null) conUsers.close(); } catch
                                                                                        (Exception ignored) {} }
                                                                                        %>
                                                                                        <% } %>

                        </main><!-- /admin-main -->
                    </div><!-- /admin-layout -->


                    <script>
// ── Auto-refresh every 30 seconds on dashboard & check-in views ──────
<% if ("dashboard".equals(view) || "checkin".equals(view)) { %>
var refreshCountdown = 30;
                            setInterval(function () {
                                refreshCountdown--;
                                if (refreshCountdown <= 0) {
                                    location.reload();
                                }
                            }, 1000);
<% } %>

                            // ── Search / filter functions ─────────────────────────────────────────

                            /** Filter the bookings management table */
                            function filterBookingTable(q) {
                                q = q.toLowerCase().trim();
                                var rows = document.querySelectorAll('#bookingTableBody tr');
                                rows.forEach(function (row) {
                                    row.style.display = (!q || row.textContent.toLowerCase().includes(q)) ? '' : 'none';
                                });
                            }

                        /** Filter the check-in/check-out table */
                        function filterCheckinTable(q) {
                            q = q.toLowerCase().trim();
                            var rows = document.querySelectorAll('#checkinTableBody tr');
                            rows.forEach(function (row) {
                                row.style.display = (!q || row.textContent.toLowerCase().includes(q)) ? '' : 'none';
                            });
                        }

                        /** Filter the users table */
                        function filterUserTable(q) {
                            q = q.toLowerCase().trim();
                            var rows = document.querySelectorAll('#userTableBody tr');
                            rows.forEach(function (row) {
                                row.style.display = (!q || row.textContent.toLowerCase().includes(q)) ? '' : 'none';
                            });
                        }
                    </script>

                </body>

                </html>