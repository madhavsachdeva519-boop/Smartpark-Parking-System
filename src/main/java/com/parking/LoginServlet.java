package com.parking;

import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServlet;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;

import java.io.IOException;
import java.security.MessageDigest;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;

/**
 * Handles user login.
 * - Blocks admin credentials: redirects with error=adminaccount
 * - Verifies hashed password against DB
 * - Creates a session on success
 */
public class LoginServlet extends HttpServlet {

    // Admin email is reserved — users cannot log in with it
    private static final String ADMIN_EMAIL = "admin@gmail.com";

    @Override
    protected void doPost(HttpServletRequest request, HttpServletResponse response)
            throws ServletException, IOException {

        String email    = request.getParameter("email");
        String password = request.getParameter("password");

        if (email == null || email.trim().isEmpty() ||
            password == null || password.trim().isEmpty()) {
            response.sendRedirect("login.html?error=empty");
            return;
        }

        // Block admin from logging in as a regular user
        if (ADMIN_EMAIL.equalsIgnoreCase(email.trim())) {
            response.sendRedirect("login.html?error=adminaccount");
            return;
        }

        Connection con = null;
        try {
            con = DBConnection.getConnection();
            if (con == null) {
                response.sendRedirect("login.html?error=dbfail");
                return;
            }

            String hashedPassword = hashPassword(password);

            String sql = "SELECT id, name, email FROM users WHERE email = ? AND password = ?";
            PreparedStatement stmt = con.prepareStatement(sql);
            stmt.setString(1, email.trim());
            stmt.setString(2, hashedPassword);
            ResultSet rs = stmt.executeQuery();

            if (rs.next()) {
                HttpSession session = request.getSession();
                session.setAttribute("userId",    rs.getInt("id"));
                session.setAttribute("userName",  rs.getString("name"));
                session.setAttribute("userEmail", rs.getString("email"));
                session.setMaxInactiveInterval(30 * 60);

                rs.close();
                stmt.close();
                response.sendRedirect("parking.jsp");
            } else {
                rs.close();
                stmt.close();
                response.sendRedirect("login.html?error=invalid");
            }

        } catch (Exception e) {
            e.printStackTrace();
            response.sendRedirect("login.html?error=exception");
        } finally {
            try { if (con != null) con.close(); } catch (Exception ignored) {}
        }
    }

    private String hashPassword(String password) {
        try {
            MessageDigest md = MessageDigest.getInstance("SHA-256");
            byte[] hash = md.digest(password.getBytes("UTF-8"));
            StringBuilder sb = new StringBuilder();
            for (byte b : hash) sb.append(String.format("%02x", b));
            return sb.toString();
        } catch (Exception e) {
            throw new RuntimeException("Password hashing failed.", e);
        }
    }
}
