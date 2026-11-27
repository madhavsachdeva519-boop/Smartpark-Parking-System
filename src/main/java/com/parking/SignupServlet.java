package com.parking;

import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServlet;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;

import java.io.IOException;
import java.io.PrintWriter;
import java.security.MessageDigest;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;

/**
 * Handles new user registration.
 * - Validates input fields
 * - Checks for duplicate email
 * - Hashes password with SHA-256 before storing
 */
public class SignupServlet extends HttpServlet {

    @Override
    protected void doPost(HttpServletRequest request, HttpServletResponse response)
            throws ServletException, IOException {

        response.setContentType("text/html");

        String name     = request.getParameter("name");
        String email    = request.getParameter("email");
        String password = request.getParameter("password");

        if (name == null || name.trim().isEmpty() ||
            email == null || email.trim().isEmpty() ||
            password == null || password.trim().isEmpty()) {
            response.sendRedirect("signup.html?error=empty");
            return;
        }

        if (password.length() < 6) {
            response.sendRedirect("signup.html?error=shortpass");
            return;
        }

        Connection con = null;
        try {
            con = DBConnection.getConnection();
            if (con == null) {
                sendError(response, "Database connection failed. Please try again later.");
                return;
            }

            String checkSql = "SELECT id FROM users WHERE email = ?";
            PreparedStatement checkStmt = con.prepareStatement(checkSql);
            checkStmt.setString(1, email.trim());
            ResultSet rs = checkStmt.executeQuery();

            if (rs.next()) {
                response.sendRedirect("signup.html?error=exists");
                return;
            }
            rs.close();
            checkStmt.close();

            String hashedPassword = hashPassword(password);

            String insertSql = "INSERT INTO users (name, email, password) VALUES (?, ?, ?)";
            PreparedStatement insertStmt = con.prepareStatement(insertSql);
            insertStmt.setString(1, name.trim());
            insertStmt.setString(2, email.trim());
            insertStmt.setString(3, hashedPassword);
            insertStmt.executeUpdate();
            insertStmt.close();

            response.sendRedirect("login.html?success=registered");

        } catch (Exception e) {
            e.printStackTrace();
            sendError(response, "An unexpected error occurred: " + e.getMessage());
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

    private void sendError(HttpServletResponse response, String message) throws IOException {
        PrintWriter out = response.getWriter();
        out.println("<html><body><h3 style='color:red;'>Error: " + message + "</h3>"
                  + "<a href='signup.html'>Go Back</a></body></html>");
    }
}
