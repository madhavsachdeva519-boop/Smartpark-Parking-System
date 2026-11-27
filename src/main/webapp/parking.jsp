<%@ page import="java.sql.*" %>
<%@ page import="com.parking.DBConnection" %>
<%@ page contentType="text/html; charset=UTF-8" %>
<%
    if (session.getAttribute("userId") == null) {
        response.sendRedirect("login.html?error=sessionexpired");
        return;
    }

    String userName = (String) session.getAttribute("userName");
    int    userId   = (int)    session.getAttribute("userId");

    // ══════════════════════════════════════════════════════════
    //  AUTO-RELEASE: Free any slot whose end_datetime has passed
    //  Runs once per page load — no background scheduler needed.
    // ══════════════════════════════════════════════════════════
    Connection conRelease = null;
    try {
        conRelease = DBConnection.getConnection();
        if (conRelease != null) {
            PreparedStatement arStmt = conRelease.prepareStatement(
                "UPDATE parking_slots ps " +
                "INNER JOIN booking_history bh ON ps.slot_id = bh.slot_id " +
                "SET ps.status = 'Available', ps.booked_by = NULL " +
                "WHERE bh.end_datetime IS NOT NULL " +
                "  AND bh.end_datetime < NOW() " +
                "  AND bh.checkout_time IS NULL " +
                "  AND ps.status IN ('Occupied', 'CheckedIn')");
            arStmt.executeUpdate();
            arStmt.close();
        }
    } catch (Exception ignored) {}
    finally { try { if (conRelease != null) conRelease.close(); } catch (Exception ignored) {} }

    // ── Dashboard counts ──────────────────────────────────────
    // activeCount = bookings where NOW() is within the booked window
    int activeCount  = 0;
    int historyCount = 0;
    Connection conDash = null;
    try {
        conDash = DBConnection.getConnection();
        if (conDash != null) {
            PreparedStatement s1 = conDash.prepareStatement(
                "SELECT COUNT(*) FROM booking_history " +
                "WHERE user_id = ? AND checkout_time IS NULL " +
                "  AND end_datetime > NOW()");
            s1.setInt(1, userId);
            ResultSet r1 = s1.executeQuery();
            if (r1.next()) activeCount = r1.getInt(1);
            r1.close(); s1.close();

            PreparedStatement s2 = conDash.prepareStatement(
                "SELECT COUNT(*) FROM booking_history WHERE user_id = ?");
            s2.setInt(1, userId);
            ResultSet r2 = s2.executeQuery();
            if (r2.next()) historyCount = r2.getInt(1);
            r2.close(); s2.close();
        }
    } catch (Exception ignored) {}
    finally { try { if (conDash != null) conDash.close(); } catch (Exception ignored) {} }

    String view = request.getParameter("view");
    if (view == null) view = "dashboard";

    // ── Live Parking Map data (for dashboard widget) ──────────
    // Stores slot info as JSON arrays for JS rendering
    java.util.List<String> mapSlots2W = new java.util.ArrayList<>();
    java.util.List<String> mapSlots4W = new java.util.ArrayList<>();
    int mapTotal=0, mapAvail=0, mapOcc=0, mapMine=0, mapBlk=0;
    Connection conMap = null;
    try {
        conMap = DBConnection.getConnection();
        if (conMap != null) {
            PreparedStatement msStmt = conMap.prepareStatement(
                "SELECT ps.slot_id, ps.vehicle_type, ps.status, " +
                "  CASE " +
                "    WHEN ps.status = 'Blocked' THEN 'Blocked' " +
                "    WHEN EXISTS (" +
                "      SELECT 1 FROM booking_history bh " +
                "      WHERE bh.slot_id = ps.slot_id AND bh.checkout_time IS NULL " +
                "        AND NOW() BETWEEN bh.start_datetime AND bh.end_datetime" +
                "    ) THEN 'Occupied' " +
                "    WHEN EXISTS (" +
                "      SELECT 1 FROM booking_history bh " +
                "      WHERE bh.slot_id = ps.slot_id AND bh.checkout_time IS NULL " +
                "        AND bh.start_datetime > NOW()" +
                "    ) THEN 'Soon' " +
                "    ELSE 'Available' " +
                "  END AS eff_status, " +
                "  (SELECT bh2.user_id FROM booking_history bh2 " +
                "   WHERE bh2.slot_id = ps.slot_id AND bh2.checkout_time IS NULL " +
                "     AND NOW() BETWEEN bh2.start_datetime AND bh2.end_datetime LIMIT 1) AS cur_uid, " +
                "  (SELECT DATE_FORMAT(bh3.end_datetime,'%H:%i') FROM booking_history bh3 " +
                "   WHERE bh3.slot_id = ps.slot_id AND bh3.checkout_time IS NULL " +
                "     AND NOW() BETWEEN bh3.start_datetime AND bh3.end_datetime LIMIT 1) AS rel_time, " +
                "  (SELECT DATE_FORMAT(bh4.start_datetime,'%H:%i') FROM booking_history bh4 " +
                "   WHERE bh4.slot_id = ps.slot_id AND bh4.checkout_time IS NULL " +
                "     AND bh4.start_datetime > NOW() ORDER BY bh4.start_datetime LIMIT 1) AS soon_time " +
                "FROM parking_slots ps ORDER BY ps.slot_id");
            ResultSet msRs = msStmt.executeQuery();
            while (msRs.next()) {
                int    msId   = msRs.getInt("slot_id");
                String msType = msRs.getString("vehicle_type");
                String msEff  = msRs.getString("eff_status");
                Object msCuid = msRs.getObject("cur_uid");
                String msRel  = msRs.getString("rel_time");
                String msSoon = msRs.getString("soon_time");
                boolean isMine = "Occupied".equals(msEff) && msCuid != null
                                 && ((Number)msCuid).intValue() == userId;
                String dispStatus = isMine ? "Mine" : msEff;
                String relTime    = msRel  != null ? msRel  : "";
                String soonTime   = msSoon != null ? msSoon : "";
                mapTotal++;
                if ("Available".equals(msEff))  mapAvail++;
                else if ("Blocked".equals(msEff)) mapBlk++;
                else if ("Occupied".equals(msEff)) { mapOcc++; if(isMine) mapMine++; }
                String entry = "{id:" + msId + ",st:'" + dispStatus + "',rel:'" + relTime + "',soon:'" + soonTime + "'}";
                if ("2W".equals(msType)) mapSlots2W.add(entry);
                else                     mapSlots4W.add(entry);
            }
            msRs.close(); msStmt.close();
        }
    } catch (Exception ignored) {}
    finally { try { if (conMap != null) conMap.close(); } catch (Exception ignored) {} }

%>
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>SmartPark – Dashboard</title>
    <link rel="stylesheet" href="css/style.css?v=4.1">
    <script src="https://cdnjs.cloudflare.com/ajax/libs/qrcodejs/1.0.0/qrcode.min.js"></script>
    <style>
        /* ── Extra styles ── */
        .vehicle-tabs { display:flex; gap:12px; margin-bottom:24px; }
        .vtab {
            flex:1; padding:14px 10px; border-radius:8px; text-align:center;
            cursor:pointer; border:2px solid var(--border);
            background:var(--bg2); transition:all 0.2s; font-weight:700;
            font-size:0.9rem; letter-spacing:1px; text-transform:uppercase; color:var(--text-muted);
        }
        .vtab.active { border-color:var(--yellow); color:var(--yellow); background:rgba(255,214,0,0.07); }
        .vtab-icon { font-size:1.6rem; display:block; margin-bottom:6px; }

        .booking-dur-row  { display:grid; grid-template-columns:1fr 1fr; gap:12px; margin-bottom:16px; }

        .field-label {
            font-size:0.75rem; color:var(--text-muted); text-transform:uppercase;
            letter-spacing:1px; margin-bottom:6px; font-weight:700;
        }
        .field-input {
            width:100%; padding:11px 12px; background:var(--bg3);
            border:1.5px solid var(--border); border-radius:6px;
            font-size:0.9rem; color:var(--text); outline:none;
            transition:border-color 0.2s;
        }
        .field-input:focus { border-color:var(--yellow); }

        .field-input[type="time"]::-webkit-calendar-picker-indicator,
        .field-input[type="date"]::-webkit-calendar-picker-indicator {
            filter: invert(1) sepia(1) saturate(2) hue-rotate(5deg);
            cursor: pointer;
        }

        .time-hint {
            font-size:0.74rem; color:var(--text-muted); margin-top:4px; line-height:1.4;
        }
        .time-error {
            color:#ff6b6b; font-size:0.8rem; margin-top:-10px;
            margin-bottom:12px; display:none;
        }

        .price-breakdown {
            background:var(--bg3); border-radius:8px; padding:14px 16px; margin:14px 0;
        }
        .pb-row {
            display:flex; justify-content:space-between;
            font-size:0.82rem; color:var(--text-muted); margin-bottom:6px;
        }
        .pb-row.total {
            border-top:1px solid var(--border); margin-top:8px; padding-top:8px;
            font-size:1rem; font-weight:900; color:var(--yellow);
        }
        .pb-row.advance { color:#60b8ff; }
        .pb-row.fee     { color:#ff9d60; }

        .advance-info-box {
            background:rgba(96,184,255,0.08); border:1px solid rgba(96,184,255,0.25);
            border-radius:6px; padding:12px 14px; margin-bottom:14px; font-size:0.8rem;
            color:#a8d8ff; line-height:1.6; display:none;
        }
        .advance-info-box strong { color:#60b8ff; }

        .pay-info-box {
            background:var(--bg3); border:1px solid var(--border);
            border-radius:8px; padding:14px 16px; margin-bottom:18px; font-size:0.8rem;
            color:var(--text-muted); line-height:1.7;
        }
        .pay-info-box .pi-title {
            font-size:0.82rem; font-weight:800; color:var(--yellow);
            text-transform:uppercase; letter-spacing:1px; margin-bottom:8px;
        }
        .pay-info-row { display:flex; justify-content:space-between; margin-bottom:3px; }
        .pay-info-row span:last-child { color:var(--text); font-weight:700; }

        .slot-section-title {
            font-size:0.82rem; font-weight:800; text-transform:uppercase;
            letter-spacing:1px; color:var(--text-muted); margin:20px 0 10px;
        }

        .col-type  { color:#a8d8ff; font-weight:700; }
        .col-date  { color:var(--text-muted); font-size:0.82rem; }
        .col-time  { color:#b8ffc8; font-size:0.82rem; }

        .expire-badge {
            font-size:0.72rem; color:#ff9d60;
            background:rgba(255,157,96,0.1); border:1px solid rgba(255,157,96,0.25);
            border-radius:4px; padding:2px 7px; display:inline-block; margin-top:3px;
        }

        /* Booked-time badge on slot cards */
        .slot-windows-badge {
            font-size:0.55rem; color:#60b8ff; margin-top:3px;
            background:rgba(96,184,255,0.12); border-radius:3px;
            padding:1px 4px; text-align:center; line-height:1.3;
            max-width:100%; overflow:hidden; text-overflow:ellipsis; white-space:nowrap;
        }

        /* ── New list-style slot cards ── */
        .slots-grid-list {
            display: flex;
            flex-direction: column;
            gap: 10px;
        }
        .slot-list-card {
            display: flex;
            align-items: flex-start;
            gap: 14px;
            padding: 14px 16px;
            border-radius: 10px;
            border: 2px solid transparent;
            transition: all 0.18s;
            position: relative;
        }
        .slot-list-card.slc-avail {
            background: rgba(74,222,128,0.07);
            border-color: rgba(74,222,128,0.3);
            cursor: pointer;
        }
        .slot-list-card.slc-avail:hover {
            background: rgba(74,222,128,0.14);
            border-color: rgba(74,222,128,0.6);
            transform: translateX(4px);
        }
        .slot-list-card.slc-occ {
            background: rgba(248,113,113,0.07);
            border-color: rgba(248,113,113,0.25);
            cursor: not-allowed; opacity: 0.85;
        }
        .slot-list-card.slc-mine {
            background: rgba(255,214,0,0.08);
            border-color: rgba(255,214,0,0.4);
        }
        .slot-list-card.slc-blocked {
            background: rgba(100,116,139,0.08);
            border-color: rgba(100,116,139,0.2);
            cursor: not-allowed; opacity: 0.6;
        }
        .slot-list-card.selected {
            border-color: var(--yellow) !important;
            background: rgba(255,214,0,0.1) !important;
        }
        .slc-left {
            display: flex;
            flex-direction: column;
            align-items: center;
            min-width: 44px;
        }
        .slc-icon { font-size: 1.6rem; line-height: 1; }
        .slc-num  { font-size: 0.68rem; font-weight: 800; color: var(--text-muted); margin-top: 3px; }
        .slc-mid  { flex: 1; }
        .slc-label {
            font-size: 0.92rem; font-weight: 800; color: var(--text);
            display: flex; align-items: center; gap: 7px; flex-wrap: wrap;
            margin-bottom: 5px;
        }
        .slc-badge {
            font-size: 0.68rem; font-weight: 700; border-radius: 4px;
            padding: 2px 8px; letter-spacing: 0.3px;
        }
        .slc-badge-free    { background: rgba(74,222,128,0.15);  color: #4ade80;      border: 1px solid rgba(74,222,128,0.3); }
        .slc-badge-partial { background: rgba(255,214,0,0.12);   color: var(--yellow); border: 1px solid rgba(255,214,0,0.3); }
        .slc-badge-occ     { background: rgba(248,113,113,0.15); color: #f87171;      border: 1px solid rgba(248,113,113,0.3); }
        .slc-badge-mine    { background: rgba(255,214,0,0.15);   color: var(--yellow); border: 1px solid rgba(255,214,0,0.4); }
        .slc-badge-blk     { background: rgba(100,116,139,0.15); color: #94a3b8;      border: 1px solid rgba(100,116,139,0.3); }
        .slc-windows-label {
            font-size: 0.72rem; color: var(--text-muted); font-weight: 700;
            text-transform: uppercase; letter-spacing: 0.8px; margin-bottom: 5px;
        }
        .slc-windows { display: flex; flex-wrap: wrap; gap: 5px; }
        .slc-win-tag {
            font-size: 0.76rem; font-weight: 700;
            background: rgba(248,113,113,0.12);
            border: 1px solid rgba(248,113,113,0.3);
            border-radius: 5px; padding: 3px 9px; color: #f87171;
        }
        .slc-free-hint {
            font-size: 0.76rem; color: #4ade80; opacity: 0.8;
        }
        .slc-right {
            display: flex; align-items: center; padding-top: 2px;
        }
        .slc-action {
            font-size: 0.8rem; font-weight: 800; color: #4ade80;
            background: rgba(74,222,128,0.1); border: 1px solid rgba(74,222,128,0.3);
            border-radius: 6px; padding: 5px 12px; white-space: nowrap;
        }
        .slc-na { font-size: 0.8rem; color: var(--text-muted); }

        /* ── Time-Slot Availability Grid ── */
        .ts-grid-wrap {
            margin: 14px 0 16px;
        }
        .ts-grid-label {
            font-size: 0.72rem; font-weight: 800; color: var(--text-muted);
            text-transform: uppercase; letter-spacing: 1px; margin-bottom: 8px;
            display: flex; align-items: center; justify-content: space-between;
        }
        .ts-grid-label .ts-legend {
            display: flex; gap: 10px; font-weight: 600; letter-spacing: 0;
        }
        .ts-legend-dot {
            display: inline-block; width: 8px; height: 8px;
            border-radius: 2px; margin-right: 4px; vertical-align: middle;
        }
        .ts-grid {
            display: grid;
            grid-template-columns: repeat(6, 1fr);
            gap: 4px;
        }
        .ts-cell {
            padding: 6px 2px;
            border-radius: 5px;
            text-align: center;
            font-size: 0.65rem;
            font-weight: 700;
            cursor: pointer;
            border: 1.5px solid transparent;
            transition: all 0.15s;
            line-height: 1.2;
            user-select: none;
        }
        .ts-cell.free {
            background: rgba(74,222,128,0.1);
            border-color: rgba(74,222,128,0.25);
            color: #4ade80;
        }
        .ts-cell.free:hover {
            background: rgba(74,222,128,0.25);
            border-color: rgba(74,222,128,0.6);
            transform: scale(1.05);
        }
        .ts-cell.booked {
            background: rgba(248,113,113,0.1);
            border-color: rgba(248,113,113,0.2);
            color: #f87171;
            cursor: not-allowed;
        }
        .ts-cell.own {
            background: rgba(255,214,0,0.12);
            border-color: rgba(255,214,0,0.35);
            color: var(--yellow);
            cursor: not-allowed;
        }
        .ts-cell.selected-start {
            background: rgba(96,184,255,0.2) !important;
            border-color: #60b8ff !important;
            color: #60b8ff !important;
            box-shadow: 0 0 0 2px rgba(96,184,255,0.3);
        }
        .ts-cell.selected-range {
            background: rgba(96,184,255,0.1) !important;
            border-color: rgba(96,184,255,0.3) !important;
            color: #60b8ff !important;
        }
        .ts-loading {
            text-align: center; color: var(--text-muted);
            font-size: 0.8rem; padding: 12px 0;
        }
        .ts-error {
            text-align: center; color: #f87171;
            font-size: 0.78rem; padding: 8px 0;
        }

        /* ── Payment status badge ── */
        .badge-pending   { background: rgba(255,157,96,0.15); color: #ff9d60; border: 1px solid rgba(255,157,96,0.3); }
        .badge-confirmed { background: rgba(74,222,128,0.15); color: #4ade80; border: 1px solid rgba(74,222,128,0.3); }
        .badge-upcoming  { background: rgba(96,184,255,0.15); color: #60b8ff; border: 1px solid rgba(96,184,255,0.3); }


        /* Booked windows info in booking panel */
        .booked-windows-box {
            background:rgba(96,184,255,0.07); border:1px solid rgba(96,184,255,0.25);
            border-radius:6px; padding:10px 12px; margin-bottom:14px; font-size:0.8rem;
            color:#a8d8ff; line-height:1.7; display:none;
        }
        .booked-windows-box strong { color:#60b8ff; display:block; margin-bottom:4px; }
        .bw-tag {
            display:inline-block; background:rgba(248,113,113,0.15);
            border:1px solid rgba(248,113,113,0.3); border-radius:4px;
            padding:2px 8px; font-size:0.76rem; color:#f87171;
            margin:2px 3px 2px 0; font-weight:700;
        }

        /* ── Live Parking Map Widget ── */
        .map-widget {
            background:var(--bg2); border:1px solid var(--border);
            border-radius:14px; padding:20px 22px; margin-bottom:28px;
        }
        .map-widget-header {
            display:flex; align-items:center; justify-content:space-between;
            margin-bottom:16px; flex-wrap:wrap; gap:10px;
        }
        .map-widget-title {
            font-size:0.95rem; font-weight:900; color:var(--text);
            text-transform:uppercase; letter-spacing:1.5px;
            display:flex; align-items:center; gap:8px;
        }
        .map-live-dot {
            width:8px; height:8px; border-radius:50%; background:#4ade80;
            box-shadow:0 0 6px #4ade80; animation:pulse-dot 1.6s infinite;
        }
        @keyframes pulse-dot {
            0%,100%{ opacity:1; transform:scale(1); }
            50%{ opacity:0.5; transform:scale(1.4); }
        }
        .map-stats {
            display:flex; gap:12px; flex-wrap:wrap;
        }
        .map-stat {
            font-size:0.78rem; font-weight:700; padding:4px 10px;
            border-radius:20px; letter-spacing:0.5px;
        }
        .map-stat.avail  { background:rgba(74,222,128,0.12); color:#4ade80; border:1px solid rgba(74,222,128,0.25); }
        .map-stat.occ    { background:rgba(248,113,113,0.12); color:#f87171; border:1px solid rgba(248,113,113,0.25); }
        .map-stat.mine   { background:rgba(255,214,0,0.12);  color:var(--yellow); border:1px solid rgba(255,214,0,0.25); }
        .map-stat.blk    { background:rgba(148,163,184,0.1); color:#94a3b8; border:1px solid rgba(148,163,184,0.2); }

        .map-section-label {
            font-size:0.72rem; font-weight:800; text-transform:uppercase;
            letter-spacing:1.5px; color:var(--text-muted); margin:14px 0 8px;
        }
        .map-grid {
            display:flex; flex-wrap:wrap; gap:7px;
        }
        .map-slot {
            width:52px; height:52px; border-radius:8px; display:flex;
            flex-direction:column; align-items:center; justify-content:center;
            font-size:0.65rem; font-weight:800; letter-spacing:0.3px;
            border:2px solid transparent; cursor:default; position:relative;
            transition:transform 0.15s;
        }
        .map-slot:hover { transform:scale(1.08); }
        .map-slot .ms-icon { font-size:1.1rem; line-height:1; }
        .map-slot .ms-id   { font-size:0.6rem; margin-top:2px; opacity:0.85; }
        .map-slot .ms-time {
            position:absolute; bottom:-17px; left:50%; transform:translateX(-50%);
            font-size:0.55rem; white-space:nowrap; color:#ff9d60; font-weight:700;
        }

        .map-slot.ms-avail  { background:rgba(74,222,128,0.12); border-color:rgba(74,222,128,0.35); color:#4ade80; }
        .map-slot.ms-occ    { background:rgba(248,113,113,0.12); border-color:rgba(248,113,113,0.35); color:#f87171; }
        .map-slot.ms-mine   { background:rgba(255,214,0,0.13);  border-color:rgba(255,214,0,0.45);  color:var(--yellow); }
        .map-slot.ms-blk    { background:rgba(100,116,139,0.1); border-color:rgba(100,116,139,0.25); color:#64748b; }
        .map-slot.ms-soon   { background:rgba(96,184,255,0.1); border-color:rgba(96,184,255,0.3); color:#60b8ff; }

        .map-legend {
            display:flex; gap:14px; flex-wrap:wrap; margin-top:18px;
            padding-top:14px; border-top:1px solid var(--border);
        }
        .ml-item {
            display:flex; align-items:center; gap:5px;
            font-size:0.75rem; color:var(--text-muted);
        }
        .ml-dot {
            width:10px; height:10px; border-radius:3px; flex-shrink:0;
        }

        /* ── Help Modal ── */
        .help-fab {
            position:fixed; bottom:24px; right:24px; width:46px; height:46px;
            border-radius:50%; background:var(--yellow); color:#000;
            font-size:1.3rem; font-weight:900; display:flex; align-items:center;
            justify-content:center; cursor:pointer; box-shadow:0 4px 16px rgba(0,0,0,0.4);
            border:none; z-index:900; text-decoration:none; transition:transform 0.2s;
        }
        .help-fab:hover { transform:scale(1.1); }

        .help-modal-overlay {
            display:none; position:fixed; inset:0; background:rgba(0,0,0,0.7);
            z-index:1000; align-items:center; justify-content:center; padding:16px;
        }
        .help-modal-overlay.open { display:flex; }
        .help-modal {
            background:var(--bg2); border:1px solid var(--border); border-radius:16px;
            max-width:520px; width:100%; max-height:88vh; overflow-y:auto;
            padding:28px 26px; position:relative;
        }
        .help-modal-close {
            position:absolute; top:14px; right:16px; background:none; border:none;
            color:var(--text-muted); font-size:1.5rem; cursor:pointer; line-height:1;
        }
        .help-modal-close:hover { color:var(--text); }
        .help-title {
            font-size:1.1rem; font-weight:900; color:var(--yellow);
            text-transform:uppercase; letter-spacing:2px; margin-bottom:4px;
        }
        .help-subtitle {
            font-size:0.8rem; color:var(--text-muted); margin-bottom:20px;
        }
        .help-section {
            margin-bottom:18px;
        }
        .help-section-title {
            font-size:0.78rem; font-weight:800; text-transform:uppercase;
            letter-spacing:1.2px; color:var(--yellow); margin-bottom:8px;
            display:flex; align-items:center; gap:7px;
        }
        .help-item {
            font-size:0.83rem; color:var(--text-muted); line-height:1.65;
            padding:8px 12px; background:var(--bg3); border-radius:8px;
            margin-bottom:6px; border-left:3px solid var(--border);
        }
        .help-item strong { color:var(--text); }
        .help-item.hi-green  { border-left-color:#4ade80; }
        .help-item.hi-red    { border-left-color:#f87171; }
        .help-item.hi-yellow { border-left-color:var(--yellow); }
        .help-item.hi-blue   { border-left-color:#60b8ff; }
        .help-divider {
            height:1px; background:var(--border); margin:16px 0;
        }
    </style>
</head>
<body style="background: linear-gradient(rgba(10, 10, 14, 0.85), rgba(10, 10, 14, 0.92)), url('images/parking-3d.jpg') center/cover fixed no-repeat; background-color: #0d0d0d;">

<nav class="navbar">
    <a class="brand" href="parking.jsp">SmartPark</a>
    <div class="nav-links">
        <span style="color:#888; font-size:0.9rem;">Welcome, <strong style="color:#fff;"><%= userName %></strong></span>
        <a href="LogoutServlet" class="btn-nav-outline" style="color:#ff6b6b !important; border-color:#ff6b6b;">&#x2192; Logout</a>
    </div>
</nav>

<!-- ==================== DASHBOARD ==================== -->
<% if ("dashboard".equals(view)) { %>
<div class="dashboard">
    <div class="view-nav-tabs">
        <a href="parking.jsp" class="view-tab active">
            🗺️ Live Map &amp; Overview
        </a>
        <a href="parking.jsp?view=slots" class="view-tab btn-cta-tab">
            🚗 Book a Slot Now &rarr;
        </a>
        <a href="#activeBookings" class="view-tab">
            📅 Active Bookings (<%= activeCount %>)
        </a>
        <a href="#bookingHistory" class="view-tab">
            🕐 History (<%= historyCount %>)
        </a>
    </div>

    <div class="dashboard-welcome">Quick Actions</div>
    <div class="quick-actions">
        <a href="parking.jsp?view=slots" class="action-card highlight">
            <div class="action-icon">🚗</div>
            <h3>Book a Slot</h3>
            <p>2-Wheeler &amp; 4-Wheeler (Interactive Grid)</p>
        </a>
        <a href="#activeBookings" class="action-card">
            <div class="action-icon">📅</div>
            <h3>Current Bookings</h3>
            <p><%= activeCount %> active</p>
        </a>
        <a href="#bookingHistory" class="action-card">
            <div class="action-icon">🕐</div>
            <h3>History</h3>
            <p><%= historyCount %> bookings</p>
        </a>
    </div>

    <!-- ══ LIVE PARKING MAP WIDGET ══ -->
    <div class="map-widget">
        <div class="map-widget-header">
            <div class="map-widget-title">
                <div class="map-live-dot"></div>
                🅿 Live Parking Map &nbsp;<span style="font-size:0.75rem;font-weight:600;color:var(--text-muted);text-transform:none;">(Click any available slot to book)</span>
            </div>
            <div class="map-stats">
                <span class="map-stat avail">✔ <%= mapAvail %> Free</span>
                <span class="map-stat occ">✖ <%= mapOcc %> Occupied</span>
                <% if (mapMine > 0) { %><span class="map-stat mine">★ <%= mapMine %> Yours</span><% } %>
                <% if (mapBlk  > 0) { %><span class="map-stat blk">🔒 <%= mapBlk %> Blocked</span><% } %>
            </div>
        </div>

        <div class="map-section-label">🛵 2-Wheeler Slots</div>
        <div class="map-grid" id="mapGrid2W"></div>

        <div class="map-section-label" style="margin-top:20px;">🚗 4-Wheeler Slots</div>
        <div class="map-grid" id="mapGrid4W"></div>

        <div class="map-legend">
            <div class="ml-item"><div class="ml-dot" style="background:#4ade80;"></div> Available (Click to book)</div>
            <div class="ml-item"><div class="ml-dot" style="background:#f87171;"></div> Occupied</div>
            <div class="ml-item"><div class="ml-dot" style="background:#FFD600;"></div> Yours</div>
            <div class="ml-item"><div class="ml-dot" style="background:#60b8ff;"></div> Booked Soon</div>
            <div class="ml-item"><div class="ml-dot" style="background:#64748b;"></div> Blocked</div>
        </div>
    </div>

    <script>
    (function(){
        var slots2W = [<%= String.join(",", mapSlots2W) %>];
        var slots4W = [<%= String.join(",", mapSlots4W) %>];

        function renderGrid(slots, containerId, icon) {
            var grid = document.getElementById(containerId);
            if (!grid) return;
            var html = '';
            for (var i = 0; i < slots.length; i++) {
                var s  = slots[i];
                var cls, label, tooltip, clickAttr;
                if      (s.st === 'Mine')      { cls='ms-mine';  label='★ Yours'; tooltip='Your slot — releases ' + (s.rel||''); clickAttr=''; }
                else if (s.st === 'Occupied')  { cls='ms-occ';   label='✖ Busy';  tooltip='Occupied until ' + (s.rel||''); clickAttr=''; }
                else if (s.st === 'Soon')      { cls='ms-soon';  label='⏳ Soon'; tooltip='Booked from ' + (s.soon||''); clickAttr=' onclick="location.href=\'parking.jsp?view=slots&slot='+s.id+'\'" style="cursor:pointer;"'; }
                else if (s.st === 'Blocked')   { cls='ms-blk';   label='🔒';      tooltip='Blocked by admin'; clickAttr=''; }
                else                           { cls='ms-avail'; label='✔ Free';  tooltip='Available — Click to Book Slot #' + s.id; clickAttr=' onclick="location.href=\'parking.jsp?view=slots&slot='+s.id+'\'" style="cursor:pointer;"'; }
                var timeTag = (s.st==='Mine' && s.rel)    ? '<div class="ms-time">⏱'+s.rel+'</div>'
                            : (s.st==='Soon' && s.soon)   ? '<div class="ms-time">⏰'+s.soon+'</div>'
                            : '';
                html += '<div class="map-slot '+cls+'" ' + clickAttr + ' title="Slot #'+s.id+' — '+tooltip+'">'
                      +   '<div class="ms-icon">'+icon+'</div>'
                      +   '<div class="ms-id">#'+s.id+'</div>'
                      +   timeTag
                      + '</div>';
            }
            grid.innerHTML = html || '<span style="color:var(--text-muted);font-size:0.8rem;">No slots found</span>';
        }

        renderGrid(slots2W, 'mapGrid2W', '🛵');
        renderGrid(slots4W, 'mapGrid4W', '🚗');
    })();
    </script>
    <!-- ══ END LIVE PARKING MAP ══ -->

    <div id="activeBookings"></div>
    <div class="section-title">Current Bookings</div>
    <%
        Connection conActive = null;
        try {
            conActive = DBConnection.getConnection();
            if (conActive != null) {
                // KEY FIX: Query booking_history directly (not parking_slots.booked_by)
                // Show all bookings where end_datetime is in the future (active + upcoming)
                PreparedStatement sa = conActive.prepareStatement(
                    "SELECT bh.id, ps.slot_id, ps.vehicle_type, " +
                    "       bh.start_datetime, bh.end_datetime " +
                    "FROM booking_history bh " +
                    "INNER JOIN parking_slots ps ON ps.slot_id = bh.slot_id " +
                    "WHERE bh.user_id = ? " +
                    "  AND bh.checkout_time IS NULL " +
                    "  AND bh.end_datetime > NOW() " +
                    "ORDER BY bh.start_datetime ASC");
                sa.setInt(1, userId);
                ResultSet ra = sa.executeQuery();
    %>
    <% if (!ra.isBeforeFirst()) { %>
        <div class="empty-state">No active bookings</div>
    <% } else { %>
        <table class="bookings-table">
            <thead><tr><th>Slot</th><th>Type</th><th>Time Window</th><th>Status</th><th>Auto-Release</th></tr></thead>
            <tbody>
            <% while (ra.next()) {
                int    asId   = ra.getInt("slot_id");
                String asType = ra.getString("vehicle_type");
                Timestamp asStart = ra.getTimestamp("start_datetime");
                Timestamp asEnd   = ra.getTimestamp("end_datetime");
                String timeWindow = "—";
                String statusLabel = "Active";
                if (asStart != null && asEnd != null) {
                    java.text.SimpleDateFormat timeFmt = new java.text.SimpleDateFormat("hh:mm a");
                    java.text.SimpleDateFormat dateFmt = new java.text.SimpleDateFormat("dd MMM");
                    java.util.Date nowDate = new java.util.Date();
                    // Show date only if not today
                    boolean isToday = dateFmt.format(nowDate).equals(dateFmt.format(asStart));
                    timeWindow = (isToday ? "" : dateFmt.format(asStart) + " ") +
                                 timeFmt.format(asStart) + " – " + timeFmt.format(asEnd);
                    // Is it upcoming (starts in future) or active (now between start & end)?
                    if (asStart.after(nowDate)) {
                        statusLabel = "Upcoming";
                    }
                }
            %>
            <tr>
                <td><strong>Slot #<%= asId %></strong></td>
                <td class="col-type"><%= "2W".equals(asType) ? "🛵 2-Wheeler" : "🚗 4-Wheeler" %></td>
                <td class="col-time"><%= timeWindow %></td>
                <td>
                    <% if ("Upcoming".equals(statusLabel)) { %>
                    <span class="badge" style="background:rgba(96,184,255,0.15);color:#60b8ff;border:1px solid rgba(96,184,255,0.3);">⏳ Upcoming</span>
                    <% } else { %>
                    <span class="badge badge-active">● Active</span>
                    <% } %>
                </td>
                <td>
                    <% if (asEnd != null) {
                        java.text.SimpleDateFormat relFmt = new java.text.SimpleDateFormat("hh:mm a, dd MMM");
                    %>
                    <span class="expire-badge">⏱ Releases at <%= relFmt.format(asEnd) %></span>
                    <% } else { %>
                    <span style="color:var(--text-muted);font-size:0.8rem;">Auto-release</span>
                    <% } %>
                </td>
            </tr>
            <% } %>
            </tbody>
        </table>
    <% } %>
    <%
                ra.close(); sa.close();
            }
        } catch (Exception e) {
            out.println("<p style='color:red;'>Error: " + e.getMessage() + "</p>");
        } finally { try { if (conActive != null) conActive.close(); } catch (Exception ignored) {} }
    %>

    <div id="bookingHistory"></div>
    <div class="section-title" style="margin-top:40px;">Booking History</div>
    <%
        Connection conHist = null;
        try {
            conHist = DBConnection.getConnection();
            if (conHist != null) {
                PreparedStatement sh = conHist.prepareStatement(
                    "SELECT slot_id, vehicle_type, hours, amount, booking_date, " +
                    "       start_datetime, end_datetime, booked_at " +
                    "FROM booking_history WHERE user_id = ? ORDER BY booked_at DESC");
                sh.setInt(1, userId);
                ResultSet rh = sh.executeQuery();
    %>
    <% if (!rh.isBeforeFirst()) { %>
        <div class="empty-state">No booking history yet</div>
    <% } else { %>
        <table class="bookings-table">
            <thead><tr><th>Slot</th><th>Type</th><th>Time Window</th><th>Date</th><th>Amount</th><th>Status</th></tr></thead>
            <tbody>
            <% while (rh.next()) {
                int    hSlot  = rh.getInt("slot_id");
                String hType  = rh.getString("vehicle_type");
                int    hHours = rh.getInt("hours");
                double hAmt   = rh.getDouble("amount");
                String hDate  = rh.getString("booking_date");
                Timestamp hStart = rh.getTimestamp("start_datetime");
                Timestamp hEnd   = rh.getTimestamp("end_datetime");
                String hTimeWindow = "—";
                if (hStart != null && hEnd != null) {
                    java.text.SimpleDateFormat tf = new java.text.SimpleDateFormat("HH:mm");
                    hTimeWindow = tf.format(hStart) + " – " + tf.format(hEnd)
                                + " (" + hHours + "h)";
                } else if (hHours > 0) {
                    hTimeWindow = hHours + "h";
                }
            %>
            <tr>
                <td><strong>Slot #<%= hSlot %></strong></td>
                <td class="col-type"><%= "2W".equals(hType) ? "🛵 2W" : "🚗 4W" %></td>
                <td class="col-time"><%= hTimeWindow %></td>
                <td class="col-date"><%= hDate != null ? hDate : "—" %></td>
                <td style="color:#FFD600; font-weight:700;">&#8377;<%= String.format("%.2f", hAmt) %></td>
                <td><span class="badge badge-done">Done</span></td>
            </tr>
            <% } %>
            </tbody>
        </table>
    <% } %>
    <%
                rh.close(); sh.close();
            }
        } catch (Exception ignored) {}
        finally { try { if (conHist != null) conHist.close(); } catch (Exception ignored) {} }
    %>
</div>

<!-- ==================== SLOTS VIEW ==================== -->
<% } else if ("slots".equals(view)) { %>

<div style="max-width:1200px; margin:0 auto; padding:24px 24px 0;">
    <div class="view-nav-tabs">
        <a href="parking.jsp" class="view-tab">
            🗺️ Live Map &amp; Overview
        </a>
        <a href="parking.jsp?view=slots" class="view-tab active btn-cta-tab">
            🚗 Book a Slot (Active)
        </a>
        <a href="parking.jsp#activeBookings" class="view-tab">
            📅 Active Bookings (<%= activeCount %>)
        </a>
        <a href="parking.jsp#bookingHistory" class="view-tab">
            🕐 History (<%= historyCount %>)
        </a>
    </div>
    <a href="parking.jsp" class="page-back">&#x2190; Back to Dashboard</a>
</div>

<div class="slots-page">
    <!-- LEFT: Slot Grid -->
    <div class="slots-left">
        <h2>Available Parking Slots</h2>

        <div class="vehicle-tabs">
            <div class="vtab active" id="tab2W" onclick="switchType('2W')">
                <span class="vtab-icon">🛵</span>2-Wheeler
            </div>
            <div class="vtab" id="tab4W" onclick="switchType('4W')">
                <span class="vtab-icon">🚗</span>4-Wheeler
            </div>
        </div>

        <div class="slots-legend">
            <div class="legend-item"><div class="dot dot-available"></div> Free (<span id="availCount">0</span>)</div>
            <div class="legend-item"><div class="dot" style="background:#FFD600;border-radius:3px;width:10px;height:10px;"></div> Partially Booked</div>
            <div class="legend-item"><div class="dot dot-occupied"></div> Occupied Now</div>
            <div class="legend-item"><div class="dot dot-mine"></div> Yours</div>
        </div>

        <% String err = request.getParameter("error");
           if (err != null) { %>
        <div class="alert alert-error" style="margin-bottom:16px;">
            <%= "slotblocked".equals(err)   ? "⛔ This slot is blocked by admin and cannot be booked."
              : "slotconflict".equals(err)  ? "⚠️ This slot is already booked for that time window. Please choose a different slot or time."
              : "dbfail".equals(err)        ? "Database error. Please try again."
              : "An error occurred. Please try again." %>
        </div>
        <% } %>

        <!-- 2-Wheeler Slots -->
        <div class="slot-section-title">🛵 2-Wheeler Slots</div>
        <div class="slots-grid-list" id="grid2W">
        <%
            Connection con2W = null;
            int avail2W = 0;
            try {
                con2W = DBConnection.getConnection();
                if (con2W != null) {
                    PreparedStatement ps2 = con2W.prepareStatement(
                        "SELECT ps.slot_id, ps.vehicle_type, ps.status, " +
                        "  CASE " +
                        "    WHEN ps.status = 'Blocked' THEN 'Blocked' " +
                        "    WHEN EXISTS (" +
                        "      SELECT 1 FROM booking_history bh " +
                        "      WHERE bh.slot_id = ps.slot_id " +
                        "        AND bh.checkout_time IS NULL " +
                        "        AND NOW() BETWEEN bh.start_datetime AND bh.end_datetime" +
                        "    ) THEN 'Occupied' " +
                        "    ELSE 'Available' " +
                        "  END AS eff_status, " +
                        "  (SELECT bh2.user_id FROM booking_history bh2 " +
                        "   WHERE bh2.slot_id = ps.slot_id " +
                        "     AND bh2.checkout_time IS NULL " +
                        "     AND NOW() BETWEEN bh2.start_datetime AND bh2.end_datetime " +
                        "   LIMIT 1) AS current_user_id " +
                        "FROM parking_slots ps WHERE ps.vehicle_type='2W' ORDER BY ps.slot_id");
                    ResultSet rs2 = ps2.executeQuery();

                    // Build per-slot booked windows for 2W
                    java.util.Map<Integer,java.util.List<String[]>> win2W = new java.util.LinkedHashMap<>();
                    Connection conW2 = DBConnection.getConnection();
                    PreparedStatement wps2 = conW2.prepareStatement(
                        "SELECT bh.slot_id, " +
                        "  DATE_FORMAT(bh.start_datetime,'%d %b %Y') AS bdate, " +
                        "  DATE_FORMAT(bh.start_datetime,'%H:%i') AS bstart, " +
                        "  DATE_FORMAT(bh.end_datetime,'%H:%i') AS bend " +
                        "FROM booking_history bh " +
                        "INNER JOIN parking_slots ps ON ps.slot_id = bh.slot_id " +
                        "WHERE ps.vehicle_type='2W' AND bh.checkout_time IS NULL " +
                        "  AND bh.end_datetime > NOW() " +
                        "ORDER BY bh.slot_id, bh.start_datetime");
                    ResultSet wrs2 = wps2.executeQuery();
                    while (wrs2.next()) {
                        int wid = wrs2.getInt("slot_id");
                        win2W.computeIfAbsent(wid, k -> new java.util.ArrayList<>())
                             .add(new String[]{wrs2.getString("bdate"), wrs2.getString("bstart"), wrs2.getString("bend")});
                    }
                    wrs2.close(); wps2.close(); conW2.close();

                    while (rs2.next()) {
                        int    sId  = rs2.getInt("slot_id");
                        String sSt  = rs2.getString("eff_status");
                        Object sBy  = rs2.getObject("current_user_id");
                        boolean avl = "Available".equals(sSt);
                        boolean mine= !avl && sBy != null && ((Number)sBy).intValue() == userId;
                        boolean blk = "Blocked".equals(sSt);
                        if (avl) avail2W++;
                        java.util.List<String[]> wins = win2W.getOrDefault(sId, new java.util.ArrayList<>());
                        boolean hasWins = !wins.isEmpty();
                        String cardClass = avl ? "slc-avail" : (mine ? "slc-mine" : (blk ? "slc-blocked" : "slc-occ"));
        %>
            <div class="slot-list-card <%= cardClass %>" id="slot-<%= sId %>"
                 <%= avl ? "onclick=\"selectSlot(" + sId + ",'Slot #" + sId + "','2W')\"" : "" %>>
                <div class="slc-left">
                    <div class="slc-icon">🛵</div>
                    <div class="slc-num">#<%= sId %></div>
                </div>
                <div class="slc-mid">
                    <div class="slc-label">
                        Slot #<%= sId %>
                        <% if (mine) { %><span class="slc-badge slc-badge-mine">★ Yours</span><% } %>
                        <% if (blk)  { %><span class="slc-badge slc-badge-blk">🔒 Blocked</span><% } %>
                        <% if (!avl && !mine && !blk) { %><span class="slc-badge slc-badge-occ">✖ Occupied Now</span><% } %>
                        <% if (avl && !hasWins) { %><span class="slc-badge slc-badge-free">✔ Fully Free Today</span><% } %>
                        <% if (avl && hasWins)  { %><span class="slc-badge slc-badge-partial">⚡ Partially Booked</span><% } %>
                    </div>
                    <% if (hasWins) { %>
                    <div class="slc-windows-label">Already booked time windows:</div>
                    <div class="slc-windows">
                        <% for (String[] w : wins) { %>
                        <span class="slc-win-tag">🚫 <%= w[0] %> &nbsp; <%= w[1] %> – <%= w[2] %></span>
                        <% } %>
                    </div>
                    <% } else if (avl) { %>
                    <div class="slc-free-hint">No bookings yet — all hours available</div>
                    <% } %>
                </div>
                <div class="slc-right">
                    <% if (avl) { %>
                    <span class="slc-action">Book →</span>
                    <% } else if (blk) { %>
                    <span class="slc-na">N/A</span>
                    <% } else { %>
                    <span class="slc-na">—</span>
                    <% } %>
                </div>
            </div>
        <%      }
                rs2.close(); ps2.close();
            }
        } catch (Exception e) { out.println("<p style='color:red;'>" + e.getMessage() + "</p>"); }
        finally { try { if (con2W != null) con2W.close(); } catch (Exception ignored) {} }
        %>
        </div>

        <!-- 4-Wheeler Slots -->
        <div class="slot-section-title" style="margin-top:24px;">🚗 4-Wheeler Slots</div>
        <div class="slots-grid-list" id="grid4W" style="display:none;">
        <%
            Connection con4W = null;
            int avail4W = 0;
            try {
                con4W = DBConnection.getConnection();
                if (con4W != null) {
                    PreparedStatement ps4 = con4W.prepareStatement(
                        "SELECT ps.slot_id, ps.vehicle_type, ps.status, " +
                        "  CASE " +
                        "    WHEN ps.status = 'Blocked' THEN 'Blocked' " +
                        "    WHEN EXISTS (" +
                        "      SELECT 1 FROM booking_history bh " +
                        "      WHERE bh.slot_id = ps.slot_id " +
                        "        AND bh.checkout_time IS NULL " +
                        "        AND NOW() BETWEEN bh.start_datetime AND bh.end_datetime" +
                        "    ) THEN 'Occupied' " +
                        "    ELSE 'Available' " +
                        "  END AS eff_status, " +
                        "  (SELECT bh2.user_id FROM booking_history bh2 " +
                        "   WHERE bh2.slot_id = ps.slot_id " +
                        "     AND bh2.checkout_time IS NULL " +
                        "     AND NOW() BETWEEN bh2.start_datetime AND bh2.end_datetime " +
                        "   LIMIT 1) AS current_user_id " +
                        "FROM parking_slots ps WHERE ps.vehicle_type='4W' ORDER BY ps.slot_id");
                    ResultSet rs4 = ps4.executeQuery();

                    // Build per-slot booked windows for 4W
                    java.util.Map<Integer,java.util.List<String[]>> win4W = new java.util.LinkedHashMap<>();
                    Connection conW4 = DBConnection.getConnection();
                    PreparedStatement wps4 = conW4.prepareStatement(
                        "SELECT bh.slot_id, " +
                        "  DATE_FORMAT(bh.start_datetime,'%d %b %Y') AS bdate, " +
                        "  DATE_FORMAT(bh.start_datetime,'%H:%i') AS bstart, " +
                        "  DATE_FORMAT(bh.end_datetime,'%H:%i') AS bend " +
                        "FROM booking_history bh " +
                        "INNER JOIN parking_slots ps ON ps.slot_id = bh.slot_id " +
                        "WHERE ps.vehicle_type='4W' AND bh.checkout_time IS NULL " +
                        "  AND bh.end_datetime > NOW() " +
                        "ORDER BY bh.slot_id, bh.start_datetime");
                    ResultSet wrs4 = wps4.executeQuery();
                    while (wrs4.next()) {
                        int wid = wrs4.getInt("slot_id");
                        win4W.computeIfAbsent(wid, k -> new java.util.ArrayList<>())
                             .add(new String[]{wrs4.getString("bdate"), wrs4.getString("bstart"), wrs4.getString("bend")});
                    }
                    wrs4.close(); wps4.close(); conW4.close();

                    while (rs4.next()) {
                        int    sId  = rs4.getInt("slot_id");
                        String sSt  = rs4.getString("eff_status");
                        Object sBy  = rs4.getObject("current_user_id");
                        boolean avl = "Available".equals(sSt);
                        boolean mine= !avl && sBy != null && ((Number)sBy).intValue() == userId;
                        boolean blk = "Blocked".equals(sSt);
                        if (avl) avail4W++;
                        java.util.List<String[]> wins = win4W.getOrDefault(sId, new java.util.ArrayList<>());
                        boolean hasWins = !wins.isEmpty();
                        String cardClass = avl ? "slc-avail" : (mine ? "slc-mine" : (blk ? "slc-blocked" : "slc-occ"));
        %>
            <div class="slot-list-card <%= cardClass %>" id="slot-<%= sId %>"
                 <%= avl ? "onclick=\"selectSlot(" + sId + ",'Slot #" + sId + "','4W')\"" : "" %>>
                <div class="slc-left">
                    <div class="slc-icon">🚗</div>
                    <div class="slc-num">#<%= sId %></div>
                </div>
                <div class="slc-mid">
                    <div class="slc-label">
                        Slot #<%= sId %>
                        <% if (mine) { %><span class="slc-badge slc-badge-mine">★ Yours</span><% } %>
                        <% if (blk)  { %><span class="slc-badge slc-badge-blk">🔒 Blocked</span><% } %>
                        <% if (!avl && !mine && !blk) { %><span class="slc-badge slc-badge-occ">✖ Occupied Now</span><% } %>
                        <% if (avl && !hasWins) { %><span class="slc-badge slc-badge-free">✔ Fully Free Today</span><% } %>
                        <% if (avl && hasWins)  { %><span class="slc-badge slc-badge-partial">⚡ Partially Booked</span><% } %>
                    </div>
                    <% if (hasWins) { %>
                    <div class="slc-windows-label">Already booked time windows:</div>
                    <div class="slc-windows">
                        <% for (String[] w : wins) { %>
                        <span class="slc-win-tag">🚫 <%= w[0] %> &nbsp; <%= w[1] %> – <%= w[2] %></span>
                        <% } %>
                    </div>
                    <% } else if (avl) { %>
                    <div class="slc-free-hint">No bookings yet — all hours available</div>
                    <% } %>
                </div>
                <div class="slc-right">
                    <% if (avl) { %>
                    <span class="slc-action">Book →</span>
                    <% } else if (blk) { %>
                    <span class="slc-na">N/A</span>
                    <% } else { %>
                    <span class="slc-na">—</span>
                    <% } %>
                </div>
            </div>
        <%      }
                rs4.close(); ps4.close();
            }
        } catch (Exception e) { out.println("<p style='color:red;'>" + e.getMessage() + "</p>"); }
        finally { try { if (con4W != null) con4W.close(); } catch (Exception ignored) {} }
        %>
        </div>

        <script>
            var avail2W = <%= avail2W %>;
            var avail4W = <%= avail4W %>;
            document.getElementById('availCount').textContent = avail2W;
        </script>
        <%-- Emit booked windows per slot as a JS map for conflict display --%>
        <%
            java.util.Map<Integer, java.util.List<String>> slotWindowMap = new java.util.LinkedHashMap<>();
            Connection conWin = null;
            try {
                conWin = DBConnection.getConnection();
                if (conWin != null) {
                    PreparedStatement winStmt = conWin.prepareStatement(
                        "SELECT slot_id, " +
                        "  DATE_FORMAT(start_datetime,'%d %b %H:%i') AS s, " +
                        "  DATE_FORMAT(end_datetime,'%H:%i') AS e " +
                        "FROM booking_history " +
                        "WHERE checkout_time IS NULL AND end_datetime > NOW() " +
                        "ORDER BY slot_id, start_datetime");
                    ResultSet winRs = winStmt.executeQuery();
                    while (winRs.next()) {
                        int wid = winRs.getInt("slot_id");
                        String ws = winRs.getString("s");
                        String we = winRs.getString("e");
                        slotWindowMap.computeIfAbsent(wid, k -> new java.util.ArrayList<>())
                                     .add(ws + " – " + we);
                    }
                    winRs.close(); winStmt.close();
                }
            } catch (Exception ignored) {}
            finally { try { if (conWin != null) conWin.close(); } catch (Exception ignored) {} }
        %>
        <script>
        var SLOT_BOOKED_WINDOWS = {
        <%  boolean firstEntry = true;
            for (java.util.Map.Entry<Integer, java.util.List<String>> e : slotWindowMap.entrySet()) {
                if (!firstEntry) out.print(",");
                firstEntry = false;
                out.print(e.getKey() + ":[");
                boolean firstW = true;
                for (String w : e.getValue()) {
                    if (!firstW) out.print(",");
                    firstW = false;
                    out.print("'" + w.replace("'", "\\'") + "'");
                }
                out.print("]");
            }
        %>
        };
        </script>
    </div>

    <!-- RIGHT: Booking Panel -->
    <div class="booking-panel">
        <h3>Booking Details</h3>

        <div id="noSlotMsg" class="no-slot-msg">
            👆 Select a vehicle type tab, then click an available slot
        </div>

        <div id="bookingForm" style="display:none;">

            <!-- Selected slot info -->
            <div class="booking-field" style="margin-bottom:20px;">
                <div class="field-label">Selected Slot</div>
                <div class="value big" id="selectedSlotLabel" style="font-size:1.4rem; font-weight:900; color:var(--yellow);">—</div>
                <div style="font-size:0.82rem; color:#888; margin-top:4px;" id="selectedTypeLabel"></div>
            </div>

            <!-- Already booked windows for this slot -->
            <div class="booked-windows-box" id="bookedWindowsBox">
                <strong>⚠️ Already Booked Time Slots (Today & Future)</strong>
                <div id="bookedWindowsList"></div>
                <div style="font-size:0.74rem;color:var(--text-muted);margin-top:5px;">Choose a different time window to avoid conflicts.</div>
            </div>

            <!-- Booking Date -->
            <div style="margin-bottom:16px;">
                <div class="field-label">Booking Date <span style="color:#60b8ff;">(Today or up to 7 days ahead)</span></div>
                <input type="date" class="field-input" id="bookingDate" onchange="onDateChange()">
            </div>

            <!-- ── TIME-SLOT AVAILABILITY GRID (NEW) ── -->
            <div class="ts-grid-wrap" id="tsGridWrap" style="display:none;">
                <div class="ts-grid-label">
                    <span>⏱ Select Time Window</span>
                    <div class="ts-legend">
                        <span><span class="ts-legend-dot" style="background:#4ade80;"></span>Free</span>
                        <span><span class="ts-legend-dot" style="background:#f87171;"></span>Booked</span>
                        <span><span class="ts-legend-dot" style="background:var(--yellow);"></span>Yours</span>
                        <span><span class="ts-legend-dot" style="background:#60b8ff;"></span>Selected</span>
                    </div>
                </div>
                <div class="ts-grid" id="tsGrid">
                    <div class="ts-loading">Loading availability…</div>
                </div>
                <div style="font-size:0.72rem;color:var(--text-muted);margin-top:6px;">
                    Click <strong style="color:#60b8ff;">start hour</strong>, then <strong style="color:#60b8ff;">end hour</strong> to select your window.
                    Or use the dropdowns below.
                </div>
            </div>

            <!-- Start Hour + End Hour -->
            <div class="booking-dur-row">
                <div>
                    <div class="field-label">Start Hour</div>
                    <select class="field-input" id="startTimeInput" onchange="updatePrice();syncGridSelection()">
                        <option value="">Select hour</option>
                        <option value="00:00">12:00 AM (00:00)</option>
                        <option value="01:00">1 AM (01:00)</option>
                        <option value="02:00">2 AM (02:00)</option>
                        <option value="03:00">3 AM (03:00)</option>
                        <option value="04:00">4 AM (04:00)</option>
                        <option value="05:00">5 AM (05:00)</option>
                        <option value="06:00">6 AM (06:00)</option>
                        <option value="07:00">7 AM (07:00)</option>
                        <option value="08:00">8 AM (08:00)</option>
                        <option value="09:00">9 AM (09:00)</option>
                        <option value="10:00">10 AM (10:00)</option>
                        <option value="11:00">11 AM (11:00)</option>
                        <option value="12:00">12 PM (12:00)</option>
                        <option value="13:00">1 PM (13:00)</option>
                        <option value="14:00">2 PM (14:00)</option>
                        <option value="15:00">3 PM (15:00)</option>
                        <option value="16:00">4 PM (16:00)</option>
                        <option value="17:00">5 PM (17:00)</option>
                        <option value="18:00">6 PM (18:00)</option>
                        <option value="19:00">7 PM (19:00)</option>
                        <option value="20:00">8 PM (20:00)</option>
                        <option value="21:00">9 PM (21:00)</option>
                        <option value="22:00">10 PM (22:00)</option>
                        <option value="23:00">11 PM (23:00)</option>
                    </select>
                </div>
                <div>
                    <div class="field-label">End Hour</div>
                    <select class="field-input" id="endTimeInput" onchange="updatePrice();syncGridSelection()">
                        <option value="">Select hour</option>
                        <option value="01:00">1 AM (01:00)</option>
                        <option value="02:00">2 AM (02:00)</option>
                        <option value="03:00">3 AM (03:00)</option>
                        <option value="04:00">4 AM (04:00)</option>
                        <option value="05:00">5 AM (05:00)</option>
                        <option value="06:00">6 AM (06:00)</option>
                        <option value="07:00">7 AM (07:00)</option>
                        <option value="08:00">8 AM (08:00)</option>
                        <option value="09:00">9 AM (09:00)</option>
                        <option value="10:00">10 AM (10:00)</option>
                        <option value="11:00">11 AM (11:00)</option>
                        <option value="12:00">12 PM (12:00)</option>
                        <option value="13:00">1 PM (13:00)</option>
                        <option value="14:00">2 PM (14:00)</option>
                        <option value="15:00">3 PM (15:00)</option>
                        <option value="16:00">4 PM (16:00)</option>
                        <option value="17:00">5 PM (17:00)</option>
                        <option value="18:00">6 PM (18:00)</option>
                        <option value="19:00">7 PM (19:00)</option>
                        <option value="20:00">8 PM (20:00)</option>
                        <option value="21:00">9 PM (21:00)</option>
                        <option value="22:00">10 PM (22:00)</option>
                        <option value="23:00">11 PM (23:00)</option>
                        <option value="24:00">12 AM (next day) (24:00)</option>
                    </select>
                </div>
            </div>
            <div style="font-size:0.74rem;color:var(--text-muted);margin-bottom:10px;margin-top:-4px;">
                &#x23F1; Slot auto-releases at end hour &bull; Max 24h per booking
            </div>
            <div id="timeError" style="color:#ff6b6b;font-size:0.82rem;margin-bottom:10px;display:none;">
                &#x26A0; End hour must be after start hour.
            </div>

            <!-- Advance booking info box -->
            <div class="advance-info-box" id="advanceInfoBox"></div>

            <!-- Price Breakdown -->
            <div class="price-breakdown">
                <div class="pb-row"><span>Vehicle Type</span><span id="pbType">&mdash;</span></div>
                <div class="pb-row"><span>Duration</span><span id="pbDuration">&mdash;</span></div>
                <div class="pb-row"><span>Parking Cost</span><span id="pbParking">&#x20B9;0</span></div>
                <div class="pb-row advance" id="pbAdvanceRow" style="display:none;">
                    <span>Security Deposit</span><span id="pbAdvance">&#x20B9;0</span>
                </div>
                <div class="pb-row fee" id="pbFeeRow" style="display:none;">
                    <span>Advance Booking Fee</span><span id="pbFee">&#x20B9;0</span>
                </div>
                <div class="pb-row total">
                    <span>Total to Pay</span><span id="pbTotal">&#x20B9;0</span>
                </div>
            </div>

            <button class="btn btn-yellow btn-full" onclick="openPaymentModal()">
                Proceed to Payment
            </button>
        </div>
    </div>
</div>

<!-- ==================== PAYMENT MODAL ==================== -->
<div class="modal-overlay" id="paymentModal">
    <div class="modal" style="max-width:460px;max-height:92vh;overflow-y:auto;">
        <button class="modal-close" onclick="closePaymentModal()">&times;</button>

        <!-- STEP 1: Confirm form -->
        <div id="paymentFormSection">
            <div style="text-align:center;margin-bottom:20px;">
                <div style="font-size:2rem;margin-bottom:6px;">&#x1F17F;&#xFE0F;</div>
                <h3 style="margin-bottom:4px;">Confirm Booking</h3>
                <p style="color:var(--text-muted);font-size:0.84rem;">Review details and confirm</p>
            </div>

            <!-- Booking summary card -->
            <div style="background:var(--bg3);border:1px solid var(--border);border-radius:10px;overflow:hidden;margin-bottom:18px;">
                <div id="piHeader" style="background:var(--yellow);padding:11px 16px;font-weight:900;font-size:0.95rem;color:#000;letter-spacing:0.5px;">
                    &mdash;
                </div>
                <div style="padding:2px 0;">
                    <div style="display:flex;justify-content:space-between;padding:10px 16px;border-bottom:1px solid var(--border);font-size:0.85rem;">
                        <span style="color:var(--text-muted);">&#x1F4C5; Date</span>
                        <span id="piDate" style="font-weight:700;">&mdash;</span>
                    </div>
                    <div style="display:flex;justify-content:space-between;padding:10px 16px;border-bottom:1px solid var(--border);font-size:0.85rem;">
                        <span style="color:var(--text-muted);">&#x23F1; Time Window</span>
                        <span id="piDuration" style="font-weight:700;">&mdash;</span>
                    </div>
                    <div style="display:flex;justify-content:space-between;padding:10px 16px;border-bottom:1px solid var(--border);font-size:0.85rem;">
                        <span style="color:var(--text-muted);">&#x1F697; Vehicle</span>
                        <span id="piType" style="font-weight:700;">&mdash;</span>
                    </div>
                    <div style="display:flex;justify-content:space-between;padding:10px 16px;border-bottom:1px solid var(--border);font-size:0.85rem;">
                        <span style="color:var(--text-muted);">&#x1F4B0; Parking Cost</span>
                        <span id="piParking" style="font-weight:800;color:var(--yellow);">&mdash;</span>
                    </div>
                    <!-- FIX: added display:none explicitly so JS toggle works correctly -->
                    <div id="piAdvanceRow" style="display:none;justify-content:space-between;padding:10px 16px;border-bottom:1px solid var(--border);font-size:0.85rem;">
                        <span style="color:var(--text-muted);">Security Deposit</span>
                        <span id="piAdvance" style="font-weight:800;color:#60b8ff;">&mdash;</span>
                    </div>
                    <div id="piFeeRow" style="display:none;justify-content:space-between;padding:10px 16px;border-bottom:1px solid var(--border);font-size:0.85rem;">
                        <span style="color:var(--text-muted);">Booking Fee</span>
                        <span id="piFee" style="font-weight:800;color:#ff9d60;">&mdash;</span>
                    </div>
                    <div style="display:flex;justify-content:space-between;padding:13px 16px;background:rgba(255,214,0,0.05);">
                        <span style="font-weight:800;font-size:0.95rem;">Total to Pay</span>
                        <span id="piTotal" style="font-weight:900;font-size:1.3rem;color:var(--yellow);">&#x20B9;0</span>
                    </div>
                </div>
            </div>

            <!-- Advance explain -->
            <div id="payAdvanceExplain" style="display:none;background:rgba(96,184,255,0.07);border:1px solid rgba(96,184,255,0.2);border-radius:6px;padding:11px 14px;margin-bottom:14px;font-size:0.78rem;color:#a8d8ff;line-height:1.6;">
                <strong style="color:#60b8ff;">&#x2139; Advance Booking:</strong> <span id="payAdvanceText"></span>
            </div>

            <!-- Name input -->
            <div style="margin-bottom:16px;">
                <label style="display:block;font-size:0.8rem;font-weight:700;color:var(--text-muted);text-transform:uppercase;letter-spacing:1px;margin-bottom:7px;">
                    Your Name
                </label>
                <input type="text" id="payerName" placeholder="Enter your full name"
                       style="width:100%;padding:12px 14px;background:var(--bg3);border:1.5px solid var(--border);border-radius:6px;font-size:0.95rem;color:var(--text);outline:none;box-sizing:border-box;"
                       onfocus="this.style.borderColor='var(--yellow)'"
                       onblur="this.style.borderColor='var(--border)'">
            </div>

            <div id="payAlertBox"></div>

            <button id="confirmBtn" class="btn btn-yellow btn-full"
                    style="font-size:0.95rem;padding:15px;letter-spacing:1.5px;"
                    onclick="processPayment()">
                &#x2705; CONFIRM &amp; BOOK &nbsp; &#x20B9;<span id="confirmBtnAmt">0</span>
            </button>
            <div style="text-align:center;margin-top:10px;">
                <a href="#" onclick="closePaymentModal();return false;"
                   style="font-size:0.82rem;color:var(--text-muted);">Cancel</a>
            </div>
        </div>

        <!-- STEP 2: Success screen -->
        <div id="successScreen" style="display:none;flex-direction:column;align-items:center;text-align:center;padding:10px 0;">
            <div style="font-size:3.5rem;margin-bottom:10px;">&#x2705;</div>
            <h3 style="color:var(--green);font-size:1.3rem;font-weight:900;text-transform:uppercase;letter-spacing:2px;margin-bottom:6px;">
                Booking Confirmed!
            </h3>
            <p id="successMsg" style="color:var(--text-muted);font-size:0.88rem;line-height:1.7;margin-bottom:18px;"></p>

            <!-- QR Code -->
            <div style="margin-bottom:14px;text-align:center;">
                <div style="font-size:0.72rem;color:var(--text-muted);text-transform:uppercase;letter-spacing:1px;margin-bottom:8px;font-weight:700;">
                    &#x1F4F1; Show this QR at the Gate
                </div>
                <div id="qrCodeBox" style="display:inline-block;background:#fff;padding:10px;border-radius:10px;box-shadow:0 4px 16px rgba(0,0,0,0.5);"></div>
            </div>

            <!-- Booking details -->
            <div id="bookingInfoCard" style="background:var(--bg3);border:1px solid var(--border);border-radius:8px;padding:12px 14px;margin-bottom:18px;text-align:left;font-size:0.82rem;width:100%;">
                <div style="font-size:0.75rem;font-weight:800;color:var(--yellow);text-transform:uppercase;letter-spacing:1px;margin-bottom:8px;">
                    &#x1F4CB; Booking Details
                </div>
                <div id="qrDetailsList"></div>
            </div>

            <div style="display:flex;gap:10px;justify-content:center;flex-wrap:wrap;">
                <button class="btn btn-yellow" onclick="finalizeBooking()">Go to Dashboard</button>
                <button class="btn" onclick="printQR()"
                        style="background:var(--bg3);color:var(--text);border:1px solid var(--border);padding:11px 20px;">
                    &#x1F5A8; Print / Save
                </button>
            </div>
        </div>
    </div>
</div>

<!-- Hidden form: submitted by finalizeBooking() to actually save to DB -->
<form id="bookForm" action="BookSlotServlet" method="post" style="display:none;">
    <input type="hidden" name="slot"           id="bookFormSlot">
    <input type="hidden" name="action"         value="book">
    <input type="hidden" name="vehicleType"    id="bookFormType">
    <input type="hidden" name="days"           value="0">
    <input type="hidden" name="hours"          id="bookFormHours">
    <input type="hidden" name="amount"         id="bookFormAmount">
    <input type="hidden" name="bookingDate"    id="bookFormDate">
    <input type="hidden" name="isAdvance"      id="bookFormAdvance">
    <input type="hidden" name="startDatetime"  id="bookFormStart">
    <input type="hidden" name="endDatetime"    id="bookFormEnd">
</form>

<% } %>

<script>
// ── Globals ──────────────────────────────────────────────────
var selectedSlotId = null;
var selectedType   = '2W';

// ── Time Slot Grid State ──────────────────────────────────────
var tsBookedHours = [];   // hours booked by others
var tsOwnHours    = [];   // hours booked by current user
var tsGridStartH  = null; // first click (start selection)

// ── Load time slot grid via AJAX ──────────────────────────────
function loadTimeSlots() {
    var slotId = selectedSlotId;
    var date   = document.getElementById('bookingDate').value;
    if (!slotId || !date) return;

    var wrap = document.getElementById('tsGridWrap');
    var grid = document.getElementById('tsGrid');
    wrap.style.display = 'block';
    grid.innerHTML = '<div class="ts-loading">Loading availability…</div>';
    tsGridStartH = null;

    fetch('BookSlotServlet?action=getTimeSlots&slotId=' + slotId + '&date=' + date)
        .then(function(r) { return r.json(); })
        .then(function(data) {
            if (data.error) {
                grid.innerHTML = '<div class="ts-error">Could not load — ' + data.error + '</div>';
                return;
            }
            tsBookedHours = data.bookedHours  || [];
            tsOwnHours    = data.ownHours     || [];
            renderTsGrid();
        })
        .catch(function() {
            grid.innerHTML = '<div class="ts-error">Network error — using dropdowns below.</div>';
        });
}

// ── Render the 24-cell grid ───────────────────────────────────
function renderTsGrid() {
    var grid = document.getElementById('tsGrid');
    var html = '';
    var HOUR_LABELS = [
        '12a','1a','2a','3a','4a','5a','6a','7a','8a','9a','10a','11a',
        '12p','1p','2p','3p','4p','5p','6p','7p','8p','9p','10p','11p'
    ];
    var selStart = document.getElementById('startTimeInput').value;
    var selEnd   = document.getElementById('endTimeInput').value;
    var selStartH = selStart ? parseInt(selStart.split(':')[0]) : -1;
    var selEndH   = selEnd   ? parseInt(selEnd.split(':')[0])   : -1;

    for (var h = 0; h < 24; h++) {
        var isOwn    = tsOwnHours.indexOf(h)    >= 0;
        var isBooked = tsBookedHours.indexOf(h) >= 0;
        var inRange  = (selStartH >= 0 && selEndH > selStartH)
                        && (h >= selStartH && h < selEndH);
        var isStart  = h === selStartH;

        var cls = 'ts-cell ';
        if (isOwn)         cls += 'own';
        else if (isBooked) cls += 'booked';
        else if (isStart)  cls += 'selected-start';
        else if (inRange)  cls += 'selected-range';
        else               cls += 'free';

        var clickable = (!isBooked && !isOwn);
        var onclick   = clickable ? 'onclick="onTsCellClick(' + h + ')"' : '';
        html += '<div class="' + cls + '" ' + onclick + ' title="' + h + ':00">'
              +   HOUR_LABELS[h]
              + '</div>';
    }
    grid.innerHTML = html;
}

// ── Handle cell click (two-click: start → end) ────────────────
function onTsCellClick(hour) {
    var isBooked = tsBookedHours.indexOf(hour) >= 0 || tsOwnHours.indexOf(hour) >= 0;
    if (isBooked) return;

    if (tsGridStartH === null) {
        tsGridStartH = hour;
        document.getElementById('startTimeInput').value =
            (hour < 10 ? '0' : '') + hour + ':00';
        document.getElementById('endTimeInput').value = '';
        syncGridSelection();
        updatePrice();
    } else {
        if (hour <= tsGridStartH) {
            tsGridStartH = hour;
            document.getElementById('startTimeInput').value =
                (hour < 10 ? '0' : '') + hour + ':00';
            document.getElementById('endTimeInput').value = '';
        } else {
            var hasConflict = false;
            for (var h = tsGridStartH; h < hour; h++) {
                if (tsBookedHours.indexOf(h) >= 0) { hasConflict = true; break; }
            }
            if (hasConflict) {
                document.getElementById('timeError').style.display = 'block';
                document.getElementById('timeError').textContent =
                    '⚠ Your selected range overlaps a booked slot. Choose a different window.';
                tsGridStartH = null;
            } else {
                document.getElementById('timeError').style.display = 'none';
                document.getElementById('endTimeInput').value =
                    (hour < 10 ? '0' : '') + hour + ':00';
                tsGridStartH = null;
            }
        }
        syncGridSelection();
        updatePrice();
    }
}

// ── Sync grid highlight when dropdowns change ─────────────────
function syncGridSelection() {
    tsGridStartH = null;
    renderTsGrid();
}

// ── Called when booking date changes ─────────────────────────
function onDateChange() {
    updatePrice();
    loadTimeSlots();
}



var PRICING = {
    '2W': { base: 30, step: 5,  secDeposit: 60,  adjustable: 30, fixedFee: 30 },
    '4W': { base: 50, step: 10, secDeposit: 100, adjustable: 80, fixedFee: 20 }
};

// ── Tab switching ─────────────────────────────────────────────
function switchType(type) {
    document.getElementById('tab2W').classList.toggle('active', type === '2W');
    document.getElementById('tab4W').classList.toggle('active', type === '4W');
    document.getElementById('grid2W').style.display = (type === '2W') ? 'flex' : 'none';
    document.getElementById('grid4W').style.display = (type === '4W') ? 'flex' : 'none';
    document.getElementById('availCount').textContent = (type === '2W') ? avail2W : avail4W;
    if (selectedSlotId && selectedType !== type) {
        var prev = document.getElementById('slot-' + selectedSlotId);
        if (prev) prev.classList.remove('selected');
        selectedSlotId = null;
        document.getElementById('noSlotMsg').style.display   = 'block';
        document.getElementById('bookingForm').style.display = 'none';
    }
}

// ── Slot selection ────────────────────────────────────────────
function selectSlot(slotId, label, type) {
    if (selectedSlotId) {
        var prev = document.getElementById('slot-' + selectedSlotId);
        if (prev) prev.classList.remove('selected');
    }
    selectedSlotId = slotId;
    selectedType   = type;
    var card = document.getElementById('slot-' + slotId);
    if (card) card.classList.add('selected');
    document.getElementById('selectedSlotLabel').textContent =
        label + ' (' + (type === '2W' ? '2-Wheeler' : '4-Wheeler') + ')';
    document.getElementById('selectedTypeLabel').textContent =
        type === '2W' ? 'Two-Wheeler Slot' : 'Four-Wheeler Slot';
    document.getElementById('noSlotMsg').style.display   = 'none';
    document.getElementById('bookingForm').style.display = 'block';

    // ── Show booked windows for selected slot ──────────────────
    var bwBox  = document.getElementById('bookedWindowsBox');
    var bwList = document.getElementById('bookedWindowsList');
    var wins   = (typeof SLOT_BOOKED_WINDOWS !== 'undefined') ? (SLOT_BOOKED_WINDOWS[slotId] || []) : [];
    if (wins.length > 0) {
        var html = '';
        for (var i = 0; i < wins.length; i++) {
            html += '<span class="bw-tag">🚫 ' + wins[i] + '</span>';
        }
        bwList.innerHTML = html;
        bwBox.style.display = 'block';
    } else {
        bwBox.style.display = 'none';
    }

    setDateConstraints();
    setDefaultTimes();
    loadTimeSlots();   // ← time slot grid
    updatePrice();

    // Scroll booking panel into view on mobile/small screens
    var bp = document.querySelector('.booking-panel');
    if (bp && window.innerWidth < 900) {
        bp.scrollIntoView({ behavior: 'smooth', block: 'start' });
    }
}

// ── Date constraints ──────────────────────────────────────────
function setDateConstraints() {
    var di  = document.getElementById('bookingDate');
    var now = new Date();
    var max = new Date(); max.setDate(now.getDate() + 7);
    di.min = now.toISOString().split('T')[0];
    di.max = max.toISOString().split('T')[0];
    if (!di.value) di.value = now.toISOString().split('T')[0];
}

// ── Default start/end hour ────────────────────────────────────
function setDefaultTimes() {
    var ss = document.getElementById('startTimeInput');
    var es = document.getElementById('endTimeInput');
    if (ss.value) return;
    var now = new Date();
    var sh  = now.getHours() + (now.getMinutes() > 0 ? 1 : 0);
    if (sh >= 24) sh = 0;
    var eh  = sh + 1;
    if (eh > 24) eh = 1;
    ss.value = (sh < 10 ? '0' : '') + sh + ':00';
    es.value = (eh < 10 ? '0' : '') + eh + ':00';
}

// ── Time helpers ──────────────────────────────────────────────
function timeToMins(t) {
    if (!t) return -1;
    var parts = t.split(':');
    return parseInt(parts[0]) * 60 + parseInt(parts[1] || 0);
}
function calcHours() {
    var s = document.getElementById('startTimeInput').value;
    var e = document.getElementById('endTimeInput').value;
    if (!s || !e) return 0;
    var diff = timeToMins(e) - timeToMins(s);
    return diff > 0 ? (diff / 60) : 0;
}

// ── Pricing ───────────────────────────────────────────────────
function calcCost(type, hours) {
    if (hours <= 0) return 0;
    var p = PRICING[type];
    return p.base + (hours - 1) * p.step;
}
function isAdvance() {
    var di = document.getElementById('bookingDate');
    if (!di.value) return false;
    var today = new Date(); today.setHours(0,0,0,0);
    var sel   = new Date(di.value); sel.setHours(0,0,0,0);
    return sel > today;
}

// ── Update price panel ────────────────────────────────────────
function updatePrice() {
    var type    = selectedType || '2W';
    var p       = PRICING[type];
    var hours   = calcHours();
    var s       = document.getElementById('startTimeInput').value;
    var e       = document.getElementById('endTimeInput').value;
    var advance = isAdvance();
    var cost    = calcCost(type, hours);
    var total   = cost;
    var secDep  = 0, advFee = 0, advText = '';

    // Validate time order
    document.getElementById('timeError').style.display =
        (s && e && hours <= 0) ? 'block' : 'none';

    // FIX: Warn if today is selected but start time is already past
    var pastWarn = document.getElementById('pastTimeWarn');
    if (!pastWarn) {
        pastWarn = document.createElement('div');
        pastWarn.id = 'pastTimeWarn';
        pastWarn.style.cssText = 'color:#ffb347;font-size:0.8rem;margin-bottom:8px;display:none;';
        pastWarn.textContent = '\u26A0 Selected start time is in the past.';
        document.getElementById('timeError').insertAdjacentElement('afterend', pastWarn);
    }
    if (!advance && s) {
        var now = new Date();
        var nowMins = now.getHours() * 60 + now.getMinutes();
        pastWarn.style.display = (timeToMins(s) < nowMins) ? 'block' : 'none';
    } else {
        pastWarn.style.display = 'none';
    }

    if (advance) {
        secDep  = p.secDeposit;
        var adj = Math.min(cost, p.adjustable);
        advFee  = p.fixedFee + (cost - adj);
        total   = secDep + advFee;
        advText = 'Security deposit Rs.' + secDep.toFixed(2) + ' + booking fee Rs.' + p.fixedFee.toFixed(2) + '.';
    }

    var durLabel = (hours > 0 && s && e) ? (s + ' - ' + e + ' (' + hours + 'h)') : '-- Select times --';

    document.getElementById('pbType').textContent     = type === '2W' ? '2-Wheeler' : '4-Wheeler';
    document.getElementById('pbDuration').textContent = durLabel;
    document.getElementById('pbParking').textContent  = 'Rs.' + cost.toFixed(2);
    document.getElementById('pbTotal').textContent    = 'Rs.' + total.toFixed(2);

    var ar = document.getElementById('pbAdvanceRow');
    var fr = document.getElementById('pbFeeRow');
    if (advance) {
        ar.style.display = 'flex';
        fr.style.display = 'flex';
        document.getElementById('pbAdvance').textContent = 'Rs.' + secDep.toFixed(2);
        document.getElementById('pbFee').textContent     = 'Rs.' + advFee.toFixed(2);
        var ib = document.getElementById('advanceInfoBox');
        ib.style.display = 'block';
        ib.innerHTML = '<strong style="color:#60b8ff;">Advance booking charges apply.</strong> ' + advText;
    } else {
        ar.style.display = 'none';
        fr.style.display = 'none';
        document.getElementById('advanceInfoBox').style.display = 'none';
    }

    window._B = {
        slotId: selectedSlotId,
        type:   type,
        hours:  hours,
        start:  s,
        end:    e,
        dur:    durLabel,
        cost:   cost,
        secDep: secDep,
        advFee: advFee,
        total:  total,
        advance: advance,
        advText: advText,
        date:   document.getElementById('bookingDate').value
    };
}

// ── Open payment modal ────────────────────────────────────────
function openPaymentModal() {
    if (!selectedSlotId) return;
    updatePrice();
    var b = window._B;
    if (!b || b.hours <= 0) {
        document.getElementById('timeError').style.display = 'block';
        return;
    }
    var slotLbl = document.getElementById('selectedSlotLabel').textContent;
    var vLabel  = b.type === '2W' ? '2-Wheeler' : '4-Wheeler';

    document.getElementById('piHeader').textContent   = slotLbl;
    document.getElementById('piType').textContent     = vLabel;
    document.getElementById('piDate').textContent     = b.date || 'Today';
    document.getElementById('piDuration').textContent = b.dur;
    document.getElementById('piParking').textContent  = 'Rs.' + b.cost.toFixed(2);
    document.getElementById('piTotal').textContent    = 'Rs.' + b.total.toFixed(2);
    document.getElementById('confirmBtnAmt').textContent = b.total.toFixed(2);

    if (b.advance) {
        document.getElementById('piAdvanceRow').style.display      = 'flex';
        document.getElementById('piFeeRow').style.display          = 'flex';
        document.getElementById('piAdvance').textContent           = 'Rs.' + b.secDep.toFixed(2);
        document.getElementById('piFee').textContent               = 'Rs.' + b.advFee.toFixed(2);
        document.getElementById('payAdvanceExplain').style.display = 'block';
        document.getElementById('payAdvanceText').textContent      = b.advText;
    } else {
        document.getElementById('piAdvanceRow').style.display      = 'none';
        document.getElementById('piFeeRow').style.display          = 'none';
        document.getElementById('payAdvanceExplain').style.display = 'none';
    }

    document.getElementById('payerName').value = '';
    document.getElementById('payAlertBox').innerHTML = '';
    document.getElementById('paymentFormSection').style.display = 'block';
    document.getElementById('successScreen').style.display      = 'none';
    document.getElementById('paymentModal').classList.add('active');
}

function closePaymentModal() {
    document.getElementById('paymentModal').classList.remove('active');
}

// ── Escape HTML helper (prevents XSS in print window) ─────────
function escHtml(str) {
    return String(str)
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;');
}

// ── Process payment (confirm button) ─────────────────────────
function processPayment() {
    var name = document.getElementById('payerName').value.trim();
    var box  = document.getElementById('payAlertBox');
    var b    = window._B;

    if (!name) {
        box.innerHTML = '<div class="alert alert-error">Please enter your name.</div>';
        return;
    }
    if (!b || !b.slotId || b.hours <= 0) {
        box.innerHTML = '<div class="alert alert-error">Invalid booking. Please go back and reselect a slot.</div>';
        return;
    }
    box.innerHTML = '';

    // Disable button to prevent double-click
    var btn = document.getElementById('confirmBtn');
    btn.disabled = true;
    btn.textContent = 'Processing...';

    try {
        var now       = new Date();
        var timeStr   = now.getHours() + ':' + (now.getMinutes()<10?'0':'') + now.getMinutes();
        var bookingId = 'SP' + now.getFullYear()
                      + (now.getMonth()<9?'0':'') + (now.getMonth()+1)
                      + (now.getDate()<10?'0':'') + now.getDate()
                      + (now.getHours()<10?'0':'') + now.getHours()
                      + (now.getMinutes()<10?'0':'') + now.getMinutes()
                      + ('00' + b.slotId).slice(-3);
        var slotLbl   = document.getElementById('selectedSlotLabel').textContent;
        var vLabel    = b.type === '2W' ? '2-Wheeler' : '4-Wheeler';

        // Success message
        document.getElementById('successMsg').innerHTML =
            'Slot <strong style="color:var(--yellow);">' + slotLbl + '</strong>'
            + ' booked ' + b.start + ' to ' + b.end
            + ' on <strong>' + (b.date || 'Today') + '</strong>.'
            + '<br>Total paid: <strong style="color:var(--yellow);">Rs.' + b.total.toFixed(2) + '</strong>';

        // FIX: Use '\n' (escaped newline) instead of a literal newline in the string.
        // A literal newline inside a JS string literal is a syntax error and breaks
        // ALL JavaScript on the page — including selectSlot(), which is why the
        // booking panel was never opening.
        var nl = '\n';
        var qrText =
            'SMARTPARK BOOKING'                     + nl +
            '=================='                    + nl +
            'ID     : ' + bookingId                 + nl +
            'Name   : ' + name                      + nl +
            'Slot   : ' + slotLbl                   + nl +
            'Vehicle: ' + vLabel                    + nl +
            'Date   : ' + (b.date||'Today')         + nl +
            'Time   : ' + b.start + ' to ' + b.end + nl +
            'Hours  : ' + b.hours                   + nl +
            'Cost   : Rs.' + b.cost.toFixed(2)      + nl +
            'Total  : Rs.' + b.total.toFixed(2)     + nl +
            'At     : ' + timeStr                   + nl +
            'Status : CONFIRMED'                    + nl +
            '=================='                    + nl +
            'SmartPark';

        var qrBox = document.getElementById('qrCodeBox');
        qrBox.innerHTML = '';
        new QRCode(qrBox, { text: qrText, width: 180, height: 180,
                            colorDark: '#000', colorLight: '#fff',
                            correctLevel: QRCode.CorrectLevel.M });

        // Details table
        var rows = [
            ['Booking ID', bookingId], ['Name', name], ['Slot', slotLbl],
            ['Vehicle', vLabel], ['Date', b.date||'Today'],
            ['Time Window', b.start + ' to ' + b.end],
            ['Duration', b.hours + ' hour(s)'],
            ['Parking Cost', 'Rs.' + b.cost.toFixed(2)],
            ['Total Paid', 'Rs.' + b.total.toFixed(2)],
            ['Booked At', timeStr], ['Status', 'CONFIRMED']
        ];
        var html = '';
        for (var i=0; i<rows.length; i++) {
            html += '<div style="display:flex;justify-content:space-between;border-bottom:1px solid var(--border);padding:5px 0;">'
                  + '<span style="color:var(--text-muted);font-size:0.82rem;">' + escHtml(rows[i][0]) + '</span>'
                  + '<span style="color:var(--text);font-weight:700;font-size:0.82rem;">'  + escHtml(rows[i][1]) + '</span>'
                  + '</div>';
        }
        document.getElementById('qrDetailsList').innerHTML = html;

        // Store for finalize/print
        window._B.bookingId   = bookingId;
        window._B.holderName  = name;
        window._B.paymentTime = timeStr;

        // Show success screen
        document.getElementById('paymentFormSection').style.display = 'none';
        document.getElementById('successScreen').style.display      = 'flex';

    } catch(err) {
        box.innerHTML = '<div class="alert alert-error">Error: ' + escHtml(err.message) + '</div>';
        btn.disabled = false;
        btn.innerHTML = '&#x2705; CONFIRM &amp; BOOK &nbsp; Rs.<span id="confirmBtnAmt">' + (b ? b.total.toFixed(2) : '0') + '</span>';
    }
}

// ── Finalize: submit to server ────────────────────────────────
function finalizeBooking() {
    var b       = window._B;
    var dateStr = b.date || new Date().toISOString().split('T')[0];
    var endVal  = b.end;
    var endDt;
    if (endVal === '24:00') {
        var d = new Date(dateStr);
        d.setDate(d.getDate()+1);
        endDt = d.toISOString().split('T')[0] + ' 00:00:00';
    } else {
        endDt = dateStr + ' ' + endVal + ':00';
    }
    document.getElementById('bookFormSlot').value    = b.slotId;
    document.getElementById('bookFormType').value    = b.type;
    document.getElementById('bookFormHours').value   = b.hours;
    document.getElementById('bookFormAmount').value  = b.total.toFixed(2);
    document.getElementById('bookFormDate').value    = dateStr;
    document.getElementById('bookFormAdvance').value = b.advance ? '1' : '0';
    document.getElementById('bookFormStart').value   = dateStr + ' ' + b.start + ':00';
    document.getElementById('bookFormEnd').value     = endDt;
    document.getElementById('bookForm').submit();
}

// ── Print ─────────────────────────────────────────────────────
function printQR() {
    var b    = window._B;
    var elem = document.querySelector('#qrCodeBox canvas') || document.querySelector('#qrCodeBox img');
    var src  = elem ? (elem.tagName==='CANVAS' ? elem.toDataURL() : elem.src) : '';
    var win  = window.open('','_blank');
    if (!win) { alert('Allow popups to print.'); return; }
    var slotLbl = escHtml(document.getElementById('selectedSlotLabel').textContent);
    win.document.write('<html><head><title>SmartPark Pass</title>'
        +'<style>body{font-family:Arial,sans-serif;padding:24px;max-width:400px;margin:0 auto;}'
        +'h2{font-size:20px;color:#111;margin-bottom:2px;}sub{color:#999;font-size:11px;}'
        +'.qr{text-align:center;margin:14px 0;}table{width:100%;border-collapse:collapse;}'
        +'td{padding:7px 4px;border-bottom:1px solid #eee;font-size:12px;}'
        +'td:first-child{color:#999;width:44%;}td:last-child{font-weight:700;text-align:right;}'
        +'.ok{background:#e8fef0;color:#16a34a;text-align:center;padding:8px;border-radius:5px;'
        +'font-weight:800;margin-top:14px;}.ft{text-align:center;color:#ccc;font-size:10px;'
        +'margin-top:14px;border-top:1px solid #eee;padding-top:10px;}'
        +'</style></head><body>'
        +'<h2>SmartPark</h2><div style="color:#999;font-size:11px;margin-bottom:14px;">Booking Confirmation</div>'
        +'<div class="qr"><img src="'+src+'" width="170" height="170"></div>'
        +'<table>'
        +'<tr><td>Booking ID</td><td>'+escHtml(b.bookingId||'')+'</td></tr>'
        +'<tr><td>Name</td><td>'+escHtml(b.holderName||'')+'</td></tr>'
        +'<tr><td>Slot</td><td>'+slotLbl+'</td></tr>'
        +'<tr><td>Vehicle</td><td>'+(b.type==='2W'?'2-Wheeler':'4-Wheeler')+'</td></tr>'
        +'<tr><td>Date</td><td>'+escHtml(b.date||'Today')+'</td></tr>'
        +'<tr><td>Time</td><td>'+escHtml(b.start||'')+' to '+escHtml(b.end||'')+'</td></tr>'
        +'<tr><td>Duration</td><td>'+(b.hours||0)+'h</td></tr>'
        +'<tr><td>Total Paid</td><td>Rs.'+b.total.toFixed(2)+'</td></tr>'
        +'</table>'
        +'<div class="ok">BOOKING CONFIRMED</div>'
        +'<div class="ft">Show QR at gate &bull; Slot releases at '+escHtml(b.end||'')+'</div>'
        +'</body></html>');
    win.document.close();
    setTimeout(function(){ win.print(); }, 400);
}

// Only attach modal click-outside listener when on slots view
var modalEl = document.getElementById('paymentModal');
if (modalEl) {
    modalEl.addEventListener('click', function(e) {
        if (e.target === this) closePaymentModal();
    });
}

window.addEventListener('load', function() {
    if (document.getElementById('bookingDate')) setDateConstraints();
    var params = new URLSearchParams(window.location.search);
    var sParam = params.get('slot');
    if (sParam) {
        var slotNum = parseInt(sParam);
        if (!isNaN(slotNum)) {
            var vehicleType = slotNum <= 10 ? '2W' : '4W';
            switchType(vehicleType);
            setTimeout(function() {
                selectSlot(slotNum, 'Slot #' + slotNum, vehicleType);
                var cardElem = document.getElementById('slot-' + slotNum);
                if (cardElem) cardElem.scrollIntoView({ behavior: 'smooth', block: 'center' });
            }, 150);
        }
    }
});
</script>

<!-- Floating Help Button -->
<button class="help-fab" onclick="document.getElementById('helpModal').classList.add('open')" title="Help & Guide">?</button>

<!-- ══ HELP MODAL ══ -->
<div class="help-modal-overlay" id="helpModal" onclick="if(event.target===this)this.classList.remove('open')">
    <div class="help-modal">
        <button class="help-modal-close" onclick="document.getElementById('helpModal').classList.remove('open')">&times;</button>

        <div class="help-title">🅿 SmartPark Help</div>
        <div class="help-subtitle">Everything you need to know about using SmartPark</div>

        <!-- How to Book -->
        <div class="help-section">
            <div class="help-section-title">🚗 How to Book a Slot</div>
            <div class="help-item hi-green">
                <strong>Step 1 — Choose a vehicle type.</strong> On the Slots page, tap the 🛵 2-Wheeler or 🚗 4-Wheeler tab to see the right slots.
            </div>
            <div class="help-item hi-green">
                <strong>Step 2 — Pick an available slot.</strong> Green slots are free. Click any green slot to open the booking panel on the right.
            </div>
            <div class="help-item hi-green">
                <strong>Step 3 — Set date &amp; time window.</strong> Choose your booking date (today or up to 7 days ahead), then pick a Start Hour and End Hour. The slot is yours only for that window.
            </div>
            <div class="help-item hi-green">
                <strong>Step 4 — Confirm &amp; pay.</strong> Click Proceed to Payment, enter your name, and confirm. You'll get a QR code as your pass.
            </div>
        </div>

        <div class="help-divider"></div>

        <!-- Live Parking Map -->
        <div class="help-section">
            <div class="help-section-title">🗺 Live Parking Map</div>
            <div class="help-item hi-yellow">
                <strong>What it shows:</strong> The map on your Dashboard shows the real-time status of every slot right now — not for the whole day, only for the current moment.
            </div>
            <div class="help-item hi-green"><strong style="color:#4ade80;">🟢 Green (Free)</strong> — The slot is available right now. Go ahead and book it.</div>
            <div class="help-item hi-red"><strong style="color:#f87171;">🔴 Red (Occupied)</strong> — Someone is currently parked in this slot. The time shown is when it will be released.</div>
            <div class="help-item hi-yellow"><strong style="color:#FFD600;">🟡 Yellow (Yours)</strong> — This is your active booking. It shows the auto-release time.</div>
            <div class="help-item hi-blue"><strong style="color:#60b8ff;">🔵 Blue (Booked Soon)</strong> — The slot is free now but has an upcoming booking. The time shown is when it will become occupied.</div>
            <div class="help-item ms-blk" style="border-left-color:#64748b;"><strong style="color:#94a3b8;">⬛ Grey (Blocked)</strong> — This slot has been blocked by the admin and cannot be booked.</div>
        </div>

        <div class="help-divider"></div>

        <!-- Time-aware bookings -->
        <div class="help-section">
            <div class="help-section-title">⏱ Time-Based Booking</div>
            <div class="help-item hi-blue">
                <strong>Slots are only occupied during your window.</strong> If Madhav books Slot 1 from 8 AM to 9 AM, the slot appears free before 8 AM and after 9 AM. Other users can book it for any other time window on the same day.
            </div>
            <div class="help-item hi-blue">
                <strong>Advance bookings stay green.</strong> If you book a slot for tomorrow, the slot will not turn red today. It only shows as occupied when your start time arrives.
            </div>
        </div>

        <div class="help-divider"></div>

        <!-- Auto-release -->
        <div class="help-section">
            <div class="help-section-title">🔄 Auto-Release</div>
            <div class="help-item hi-red">
                <strong>Slots release themselves automatically.</strong> When your booking's end time passes, the slot is freed automatically. You do not need to do anything.
            </div>
            <div class="help-item hi-red">
                <strong>Manual release is disabled.</strong> You cannot release a slot early. The system ensures the slot stays reserved for your full booked window so no one else can take it mid-session.
            </div>
        </div>

        <div class="help-divider"></div>

        <!-- Pricing -->
        <div class="help-section">
            <div class="help-section-title">💰 Pricing</div>
            <div class="help-item hi-yellow">
                <strong>2-Wheeler:</strong> ₹30 base + ₹5 per hour. Advance bookings require a ₹60 security deposit + ₹30 booking fee.
            </div>
            <div class="help-item hi-yellow">
                <strong>4-Wheeler:</strong> ₹50 base + ₹10 per hour. Advance bookings require a ₹100 security deposit + ₹20 booking fee.
            </div>
        </div>

        <div class="help-divider"></div>

        <!-- Tips -->
        <div class="help-section">
            <div class="help-section-title">💡 Tips</div>
            <div class="help-item">Show the QR code at the gate to check in. You can print or save it after booking.</div>
            <div class="help-item">The Dashboard refreshes slot statuses each time the page loads. Reload the page to see the latest map.</div>
            <div class="help-item">Booking history shows all your past bookings under the Current Bookings section.</div>
        </div>

    </div>
</div>
<!-- ══ END HELP MODAL ══ -->

</body>
</html>
