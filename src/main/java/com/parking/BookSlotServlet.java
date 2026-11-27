package com.parking;

import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServlet;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;

import java.io.IOException;
import java.io.PrintWriter;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.Timestamp;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;

/**
 * BookSlotServlet
 * ---------------
 *
 * GET  ?action=getTimeSlots&slotId=X&date=YYYY-MM-DD
 *      → Returns JSON with booked ranges for a slot on a given date.
 *        Used by the hourly time-slot grid in parking.jsp.
 *
 * GET  ?action=getPrice&type=2W|4W&hours=N&date=YYYY-MM-DD
 *      → Returns JSON with dynamic pricing breakdown.
 *
 * POST (no action / action=book)
 *      → Books a slot (saves to DB as Pending → then Confirmed after UI confirm).
 *
 * POST action=confirmPayment&bookingId=X
 *      → Updates payment_status = 'Confirmed', booking_status = 'Upcoming'|'Active'
 *
 * POST action=release
 *      → No-op (auto-expiry handles release).
 */
public class BookSlotServlet extends HttpServlet {

    private static final DateTimeFormatter DT_FMT =
            DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss");

    // ══════════════════════════════════════════════════════════════
    //  GET  — JSON API endpoints
    // ══════════════════════════════════════════════════════════════

    @Override
    protected void doGet(HttpServletRequest request, HttpServletResponse response)
            throws ServletException, IOException {

        // Session guard
        HttpSession session = request.getSession(false);
        if (session == null || session.getAttribute("userId") == null) {
            sendJsonError(response, 401, "Not authenticated");
            return;
        }

        int    userId = (int) session.getAttribute("userId");
        String action = request.getParameter("action");

        response.setContentType("application/json;charset=UTF-8");
        response.setHeader("Cache-Control", "no-cache");

        if ("getTimeSlots".equals(action)) {
            handleGetTimeSlots(request, response, userId);
        } else if ("getPrice".equals(action)) {
            handleGetPrice(request, response);
        } else {
            sendJsonError(response, 400, "Unknown action");
        }
    }

    // ── GET: /BookSlotServlet?action=getTimeSlots&slotId=X&date=YYYY-MM-DD ──
    //
    // Returns:
    // {
    //   "slotId": 5,
    //   "date": "2026-04-20",
    //   "ranges": [
    //     { "start": "09:00", "end": "12:00", "isOwn": false },
    //     { "start": "15:00", "end": "17:00", "isOwn": true  }
    //   ],
    //   "bookedHours": [9,10,11,15,16]   // flat array for fast JS lookup
    //   "ownHours":    [15,16]
    // }
    private void handleGetTimeSlots(HttpServletRequest request,
                                     HttpServletResponse response,
                                     int userId) throws IOException {

        String slotParam = request.getParameter("slotId");
        String dateParam = request.getParameter("date");

        if (slotParam == null || dateParam == null || dateParam.trim().isEmpty()) {
            sendJsonError(response, 400, "Missing slotId or date");
            return;
        }

        int slotId;
        try {
            slotId = Integer.parseInt(slotParam.trim());
        } catch (NumberFormatException e) {
            sendJsonError(response, 400, "Invalid slotId");
            return;
        }

        Connection con = null;
        try {
            con = DBConnection.getConnection();
            if (con == null) {
                sendJsonError(response, 500, "DB connection failed");
                return;
            }

            // Fetch all active (non-checked-out, non-expired) bookings for this slot on this date.
            // We look at records where the booking window overlaps with the given calendar date.
            PreparedStatement ps = con.prepareStatement(
                "SELECT " +
                "  HOUR(start_datetime)  AS start_h, " +
                "  HOUR(end_datetime)    AS end_h, " +
                "  MINUTE(end_datetime)  AS end_m, " +
                "  TIME_FORMAT(start_datetime,'%H:%i') AS start_str, " +
                "  TIME_FORMAT(end_datetime,'%H:%i')   AS end_str, " +
                "  user_id " +
                "FROM booking_history " +
                "WHERE slot_id = ? " +
                "  AND checkout_time IS NULL " +
                "  AND payment_status != 'Failed' " +
                "  AND end_datetime > NOW() " +
                "  AND DATE(start_datetime) = ? " +
                "ORDER BY start_datetime");
            ps.setInt(1, slotId);
            ps.setString(2, dateParam.trim());
            ResultSet rs = ps.executeQuery();

            StringBuilder rangesJson  = new StringBuilder();
            StringBuilder bookedHours = new StringBuilder();
            StringBuilder ownHours    = new StringBuilder();
            boolean firstRange = true;

            while (rs.next()) {
                int    startH  = rs.getInt("start_h");
                int    endH    = rs.getInt("end_h");
                int    endM    = rs.getInt("end_m");
                String startS  = rs.getString("start_str");
                String endS    = rs.getString("end_str");
                boolean isOwn  = rs.getInt("user_id") == userId;

                // Collect range object
                if (!firstRange) rangesJson.append(",");
                firstRange = false;
                rangesJson.append("{\"start\":\"").append(startS)
                          .append("\",\"end\":\"").append(endS)
                          .append("\",\"isOwn\":").append(isOwn).append("}");

                // Expand into individual hours (e.g. 9–12 means hours 9,10,11 are occupied)
                // End hour is only included if there are minutes past the hour
                int effectiveEndH = (endM > 0) ? endH + 1 : endH;
                for (int h = startH; h < effectiveEndH; h++) {
                    if (h > 23) break;
                    if (bookedHours.length() > 0) bookedHours.append(",");
                    bookedHours.append(h);
                    if (isOwn) {
                        if (ownHours.length() > 0) ownHours.append(",");
                        ownHours.append(h);
                    }
                }
            }
            rs.close();
            ps.close();

            PrintWriter out = response.getWriter();
            out.write("{\"slotId\":" + slotId
                    + ",\"date\":\"" + dateParam.trim() + "\""
                    + ",\"ranges\":[" + rangesJson + "]"
                    + ",\"bookedHours\":[" + bookedHours + "]"
                    + ",\"ownHours\":[" + ownHours + "]}");

        } catch (Exception e) {
            e.printStackTrace();
            sendJsonError(response, 500, "Server error: " + e.getMessage());
        } finally {
            try { if (con != null) con.close(); } catch (Exception ignored) {}
        }
    }

    // ── GET: /BookSlotServlet?action=getPrice&type=2W|4W&hours=N&date=YYYY-MM-DD ──
    //
    // Returns:
    // { "type":"4W","hours":3,"cost":70.00,"secDeposit":0,"bookingFee":0,
    //   "total":70.00,"isAdvance":false }
    private void handleGetPrice(HttpServletRequest request,
                                 HttpServletResponse response) throws IOException {

        String type      = request.getParameter("type");
        String hoursStr  = request.getParameter("hours");
        String dateParam = request.getParameter("date");

        if (type == null || type.isEmpty()) type = "4W";

        int hours = 1;
        try { hours = Integer.parseInt(hoursStr != null ? hoursStr.trim() : "1"); }
        catch (NumberFormatException ignored) {}
        if (hours <= 0) hours = 1;

        double base = "2W".equals(type) ? 30.0 : 50.0;
        double step = "2W".equals(type) ?  5.0 : 10.0;
        double cost = base + (hours - 1) * step;

        boolean isAdvance = false;
        if (dateParam != null && !dateParam.isEmpty()) {
            try {
                LocalDate today    = LocalDate.now();
                LocalDate bookDate = LocalDate.parse(dateParam.trim());
                isAdvance = bookDate.isAfter(today);
            } catch (Exception ignored) {}
        }

        double secDeposit = 0, bookingFee = 0, total = cost;
        if (isAdvance) {
            secDeposit = "2W".equals(type) ?  60.0 : 100.0;
            bookingFee = "2W".equals(type) ?  30.0 :  20.0;
            total      = cost + secDeposit + bookingFee;
        }

        response.getWriter().write(
            String.format(
                "{\"type\":\"%s\",\"hours\":%d,\"cost\":%.2f," +
                "\"secDeposit\":%.2f,\"bookingFee\":%.2f," +
                "\"total\":%.2f,\"isAdvance\":%b}",
                type, hours, cost, secDeposit, bookingFee, total, isAdvance));
    }

    // ══════════════════════════════════════════════════════════════
    //  POST — Book a slot / confirm payment / release
    // ══════════════════════════════════════════════════════════════

    @Override
    protected void doPost(HttpServletRequest request, HttpServletResponse response)
            throws ServletException, IOException {

        HttpSession session = request.getSession(false);
        if (session == null || session.getAttribute("userId") == null) {
            response.sendRedirect("login.html?error=sessionexpired");
            return;
        }

        int    userId = (int) session.getAttribute("userId");
        String action = request.getParameter("action");

        // ── confirmPayment action ──────────────────────────────────
        if ("confirmPayment".equals(action)) {
            handleConfirmPayment(request, response, userId);
            return;
        }

        // ── Release action (disabled — auto-expiry handles it) ─────
        if ("release".equals(action)) {
            response.sendRedirect("parking.jsp");
            return;
        }

        // ── Default: Book a slot ──────────────────────────────────
        handleBookSlot(request, response, userId);
    }

    // ── POST: confirmPayment ──────────────────────────────────────
    // Called after the user confirms in the payment modal.
    // Updates: payment_status='Confirmed', booking_status='Upcoming'|'Active'
    private void handleConfirmPayment(HttpServletRequest request,
                                       HttpServletResponse response,
                                       int userId) throws IOException {

        String bookingIdParam = request.getParameter("bookingId");
        if (bookingIdParam == null) {
            response.sendRedirect("parking.jsp?error=noid");
            return;
        }

        int bookingId;
        try { bookingId = Integer.parseInt(bookingIdParam.trim()); }
        catch (NumberFormatException e) {
            response.sendRedirect("parking.jsp?error=invalidid");
            return;
        }

        Connection con = null;
        try {
            con = DBConnection.getConnection();
            if (con == null) {
                response.sendRedirect("parking.jsp?error=dbfail");
                return;
            }

            // Determine appropriate booking_status based on timing
            PreparedStatement checkPs = con.prepareStatement(
                "SELECT start_datetime, end_datetime FROM booking_history " +
                "WHERE id = ? AND user_id = ?");
            checkPs.setInt(1, bookingId);
            checkPs.setInt(2, userId);
            ResultSet checkRs = checkPs.executeQuery();

            if (!checkRs.next()) {
                checkRs.close(); checkPs.close();
                response.sendRedirect("parking.jsp?error=notfound");
                return;
            }

            Timestamp startTs = checkRs.getTimestamp("start_datetime");
            Timestamp endTs   = checkRs.getTimestamp("end_datetime");
            checkRs.close(); checkPs.close();

            Timestamp now = new Timestamp(System.currentTimeMillis());
            String newStatus = "Upcoming";
            if (startTs != null && endTs != null) {
                if (!now.before(startTs) && now.before(endTs)) newStatus = "Active";
                else if (!now.before(endTs)) newStatus = "Completed";
            }

            PreparedStatement updPs = con.prepareStatement(
                "UPDATE booking_history " +
                "SET payment_status = 'Confirmed', booking_status = ? " +
                "WHERE id = ? AND user_id = ?");
            updPs.setString(1, newStatus);
            updPs.setInt(2, bookingId);
            updPs.setInt(3, userId);
            updPs.executeUpdate();
            updPs.close();

            response.sendRedirect("parking.jsp?success=booked");

        } catch (Exception e) {
            e.printStackTrace();
            response.sendRedirect("parking.jsp?error=exception");
        } finally {
            try { if (con != null) con.close(); } catch (Exception ignored) {}
        }
    }

    // ── POST: Book a slot ─────────────────────────────────────────
    private void handleBookSlot(HttpServletRequest request,
                                 HttpServletResponse response,
                                 int userId) throws IOException {

        String slotParam        = request.getParameter("slot");
        String vehicleType      = request.getParameter("vehicleType");
        String amountParam      = request.getParameter("amount");
        String dateParam        = request.getParameter("bookingDate");
        String isAdvance        = request.getParameter("isAdvance");
        String startDatetimeStr = request.getParameter("startDatetime");
        String endDatetimeStr   = request.getParameter("endDatetime");
        String hoursParam       = request.getParameter("hours");
        String daysParam        = request.getParameter("days");

        // ── Validate slot id ─────────────────────────────────────
        if (slotParam == null || slotParam.trim().isEmpty()) {
            response.sendRedirect("parking.jsp?view=slots&error=noslot");
            return;
        }
        int slotId;
        try {
            slotId = Integer.parseInt(slotParam.trim());
        } catch (NumberFormatException e) {
            response.sendRedirect("parking.jsp?view=slots&error=invalidslot");
            return;
        }

        // ── Parse numeric fields ──────────────────────────────────
        int    days   = 0;
        int    hours  = 1;
        double amount = 0;
        try { days   = Integer.parseInt(daysParam  != null ? daysParam.trim()  : "0"); } catch (Exception ignored) {}
        try { hours  = Integer.parseInt(hoursParam != null ? hoursParam.trim() : "1"); } catch (Exception ignored) {}
        try { amount = Double.parseDouble(amountParam != null ? amountParam.trim() : "0"); } catch (Exception ignored) {}
        if (hours <= 0) hours = 1;

        if (vehicleType == null || vehicleType.isEmpty()) vehicleType = "4W";
        if (dateParam   == null || dateParam.isEmpty())   dateParam   = LocalDate.now().toString();

        // ── Parse datetimes — always produce a valid Timestamp ────
        Timestamp startTs;
        Timestamp endTs;

        try {
            if (startDatetimeStr != null && !startDatetimeStr.trim().isEmpty()
                    && !startDatetimeStr.trim().equalsIgnoreCase("null")) {
                startTs = Timestamp.valueOf(
                        LocalDateTime.parse(startDatetimeStr.trim(), DT_FMT));
            } else {
                startTs = new Timestamp(System.currentTimeMillis());
            }
        } catch (Exception e) {
            System.err.println("[BookSlotServlet] startDatetime parse error '"
                    + startDatetimeStr + "': " + e.getMessage());
            startTs = new Timestamp(System.currentTimeMillis());
        }

        try {
            if (endDatetimeStr != null && !endDatetimeStr.trim().isEmpty()
                    && !endDatetimeStr.trim().equalsIgnoreCase("null")) {
                endTs = Timestamp.valueOf(
                        LocalDateTime.parse(endDatetimeStr.trim(), DT_FMT));
            } else {
                endTs = new Timestamp(startTs.getTime() + (long) hours * 3_600_000L);
            }
        } catch (Exception e) {
            System.err.println("[BookSlotServlet] endDatetime parse error '"
                    + endDatetimeStr + "': " + e.getMessage());
            endTs = new Timestamp(startTs.getTime() + (long) hours * 3_600_000L);
        }

        // Guard: end must be strictly after start
        if (!endTs.after(startTs)) {
            endTs = new Timestamp(startTs.getTime() + 3_600_000L);
        }

        // Determine booking_status from timing
        Timestamp now = new Timestamp(System.currentTimeMillis());
        String bookingStatus = startTs.after(now) ? "Upcoming" : "Active";

        // payment_status: 'Pending' initially — confirmed by confirmPayment action
        // NOTE: In this implementation we go straight to 'Confirmed' since payment
        // is handled client-side (no real payment gateway). Change to 'Pending' if
        // integrating a real payment gateway and using the confirmPayment flow.
        String paymentStatus = "Confirmed";

        Connection con = null;
        try {
            con = DBConnection.getConnection();
            if (con == null) {
                response.sendRedirect("parking.jsp?view=slots&error=dbfail");
                return;
            }

            // ── Check slot exists and is not blocked ──────────────
            PreparedStatement checkStmt = con.prepareStatement(
                    "SELECT status FROM parking_slots WHERE slot_id = ?");
            checkStmt.setInt(1, slotId);
            ResultSet rs = checkStmt.executeQuery();

            if (!rs.next()) {
                rs.close(); checkStmt.close();
                response.sendRedirect("parking.jsp?view=slots&error=invalidslot");
                return;
            }
            String slotStatus = rs.getString("status");
            rs.close();
            checkStmt.close();

            if ("Blocked".equals(slotStatus)) {
                response.sendRedirect("parking.jsp?view=slots&error=slotblocked");
                return;
            }

            // ── Overlap check ─────────────────────────────────────
            PreparedStatement overlapStmt = con.prepareStatement(
                    "SELECT COUNT(*) FROM booking_history " +
                    "WHERE slot_id = ? " +
                    "  AND checkout_time IS NULL " +
                    "  AND payment_status != 'Failed' " +
                    "  AND start_datetime < ? " +
                    "  AND end_datetime   > ?");
            overlapStmt.setInt(1, slotId);
            overlapStmt.setTimestamp(2, endTs);
            overlapStmt.setTimestamp(3, startTs);
            ResultSet overlapRs = overlapStmt.executeQuery();
            overlapRs.next();
            int overlapCount = overlapRs.getInt(1);
            overlapRs.close();
            overlapStmt.close();

            if (overlapCount > 0) {
                response.sendRedirect("parking.jsp?view=slots&error=slotconflict");
                return;
            }

            // ── Mark slot Occupied ────────────────────────────────
            PreparedStatement bookStmt = con.prepareStatement(
                    "UPDATE parking_slots " +
                    "SET status = 'Occupied', booked_by = ? " +
                    "WHERE slot_id = ?");
            bookStmt.setInt(1, userId);
            bookStmt.setInt(2, slotId);
            bookStmt.executeUpdate();
            bookStmt.close();

            // ── Insert booking_history ────────────────────────────
            PreparedStatement histStmt = con.prepareStatement(
                    "INSERT INTO booking_history " +
                    "(user_id, slot_id, vehicle_type, days, hours, amount, " +
                    " advance_fee, booking_date, booked_at, " +
                    " start_datetime, end_datetime, checkin_time, checkout_time, " +
                    " payment_status, booking_status) " +
                    "VALUES (?, ?, ?, ?, ?, ?, ?, ?, NOW(), ?, ?, NULL, NULL, ?, ?)");
            histStmt.setInt(1, userId);
            histStmt.setInt(2, slotId);
            histStmt.setString(3, vehicleType);
            histStmt.setInt(4, days);
            histStmt.setInt(5, hours);
            histStmt.setDouble(6, amount);
            histStmt.setDouble(7, "1".equals(isAdvance) ? amount : 0);
            histStmt.setString(8, dateParam);
            histStmt.setTimestamp(9, startTs);
            histStmt.setTimestamp(10, endTs);
            histStmt.setString(11, paymentStatus);
            histStmt.setString(12, bookingStatus);
            histStmt.executeUpdate();
            histStmt.close();

            response.sendRedirect("parking.jsp?success=booked");

        } catch (Exception e) {
            e.printStackTrace();
            response.sendRedirect("parking.jsp?view=slots&error=exception");
        } finally {
            try { if (con != null) con.close(); } catch (Exception ignored) {}
        }
    }

    // ── Helper ────────────────────────────────────────────────────
    private void sendJsonError(HttpServletResponse response, int code, String msg)
            throws IOException {
        response.setStatus(code);
        response.setContentType("application/json;charset=UTF-8");
        response.getWriter().write("{\"error\":\"" + msg.replace("\"", "'") + "\"}");
    }
}
