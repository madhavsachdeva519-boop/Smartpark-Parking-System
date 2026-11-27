package com.parking;

import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServlet;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;

import java.io.IOException;
import java.sql.Connection;
import java.sql.PreparedStatement;

/**
 * AdminActionServlet
 * ------------------
 * Handles all admin POST actions:
 *   block        → Sets parking_slots.status = 'Blocked'
 *   unblock      → Sets parking_slots.status = 'Available'
 *   checkin      → Sets status = 'CheckedIn', records checkin_time in booking_history
 *   checkout     → Sets status = 'Available', clears booked_by, records checkout_time
 *   adminRelease → Force-releases an occupied slot
 *
 * Mapped to: /AdminActionServlet
 */
public class AdminActionServlet extends HttpServlet {

    @Override
    protected void doPost(HttpServletRequest request, HttpServletResponse response)
            throws ServletException, IOException {

        HttpSession session = request.getSession(false);
        if (session == null || session.getAttribute("adminLoggedIn") == null) {
            response.sendRedirect("admin_login.html");
            return;
        }

        String action    = request.getParameter("action");
        String slotParam = request.getParameter("slotId");

        if (slotParam == null || slotParam.trim().isEmpty()) {
            response.sendRedirect("admin.jsp?view=slots&error=noslot");
            return;
        }

        int slotId;
        try {
            slotId = Integer.parseInt(slotParam.trim());
        } catch (NumberFormatException e) {
            response.sendRedirect("admin.jsp?view=slots&error=invalidslot");
            return;
        }

        if (action == null || action.trim().isEmpty()) {
            response.sendRedirect("admin.jsp?view=slots&error=noaction");
            return;
        }

        Connection con = null;
        try {
            con = DBConnection.getConnection();
            if (con == null) {
                response.sendRedirect("admin.jsp?error=dbfail");
                return;
            }

            switch (action) {

                case "block": {
                    PreparedStatement ps = con.prepareStatement(
                        "UPDATE parking_slots SET status = 'Blocked' " +
                        "WHERE slot_id = ? AND status = 'Available'");
                    ps.setInt(1, slotId);
                    ps.executeUpdate();
                    ps.close();
                    response.sendRedirect("admin.jsp?view=slots&msg=blocked");
                    break;
                }

                case "unblock": {
                    PreparedStatement ps = con.prepareStatement(
                        "UPDATE parking_slots SET status = 'Available' " +
                        "WHERE slot_id = ? AND status = 'Blocked'");
                    ps.setInt(1, slotId);
                    ps.executeUpdate();
                    ps.close();
                    response.sendRedirect("admin.jsp?view=slots&msg=unblocked");
                    break;
                }

                case "checkin": {
                    PreparedStatement psSlot = con.prepareStatement(
                        "UPDATE parking_slots SET status = 'CheckedIn' " +
                        "WHERE slot_id = ? AND status = 'Occupied'");
                    psSlot.setInt(1, slotId);
                    psSlot.executeUpdate();
                    psSlot.close();

                    PreparedStatement psHist = con.prepareStatement(
                        "UPDATE booking_history SET checkin_time = NOW() " +
                        "WHERE slot_id = ? AND checkin_time IS NULL " +
                        "ORDER BY id DESC LIMIT 1");
                    psHist.setInt(1, slotId);
                    psHist.executeUpdate();
                    psHist.close();

                    response.sendRedirect("admin.jsp?view=checkin&msg=checkedin");
                    break;
                }

                case "checkout": {
                    PreparedStatement psHist = con.prepareStatement(
                        "UPDATE booking_history SET checkout_time = NOW() " +
                        "WHERE slot_id = ? AND checkout_time IS NULL " +
                        "ORDER BY id DESC LIMIT 1");
                    psHist.setInt(1, slotId);
                    psHist.executeUpdate();
                    psHist.close();

                    PreparedStatement psSlot = con.prepareStatement(
                        "UPDATE parking_slots SET status = 'Available', booked_by = NULL " +
                        "WHERE slot_id = ? AND status = 'CheckedIn'");
                    psSlot.setInt(1, slotId);
                    psSlot.executeUpdate();
                    psSlot.close();

                    response.sendRedirect("admin.jsp?view=checkin&msg=checkedout");
                    break;
                }

                case "adminRelease": {
                    PreparedStatement ps = con.prepareStatement(
                        "UPDATE parking_slots SET status = 'Available', booked_by = NULL " +
                        "WHERE slot_id = ?");
                    ps.setInt(1, slotId);
                    ps.executeUpdate();
                    ps.close();
                    response.sendRedirect("admin.jsp?view=slots&msg=released");
                    break;
                }

                default:
                    response.sendRedirect("admin.jsp?view=slots&error=unknownaction");
            }

        } catch (Exception e) {
            e.printStackTrace();
            response.sendRedirect("admin.jsp?error=" + e.getMessage().replaceAll("[^a-zA-Z0-9]", "_"));
        } finally {
            try { if (con != null) con.close(); } catch (Exception ignored) {}
        }
    }
}
