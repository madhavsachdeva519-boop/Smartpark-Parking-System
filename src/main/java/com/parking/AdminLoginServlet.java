package com.parking;

import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServlet;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;

import java.io.IOException;

/**
 * AdminLoginServlet
 * -----------------
 * Handles admin authentication with hardcoded credentials.
 *
 * Mapped to: /AdminLoginServlet
 *   POST → login
 *   GET ?action=logout → logout
 */
public class AdminLoginServlet extends HttpServlet {

    private static final String ADMIN_USERNAME = "admin@gmail.com";
    private static final String ADMIN_PASSWORD = "admin123";
    private static final String ADMIN_NAME     = "Administrator";

    @Override
    protected void doPost(HttpServletRequest request, HttpServletResponse response)
            throws ServletException, IOException {

        String adminUser = request.getParameter("adminUser");
        String adminPass = request.getParameter("adminPass");

        if (adminUser == null || adminUser.trim().isEmpty() ||
            adminPass == null || adminPass.trim().isEmpty()) {
            response.sendRedirect("admin_login.html?error=empty");
            return;
        }

        try {
            if (ADMIN_USERNAME.equals(adminUser.trim()) &&
                ADMIN_PASSWORD.equals(adminPass.trim())) {

                HttpSession session = request.getSession();
                session.setAttribute("adminLoggedIn", true);
                session.setAttribute("adminName",     ADMIN_NAME);
                session.setMaxInactiveInterval(60 * 60);

                response.sendRedirect("admin.jsp");

            } else {
                response.sendRedirect("admin_login.html?error=invalid");
            }

        } catch (Exception e) {
            e.printStackTrace();
            response.sendRedirect("admin_login.html?error=exception");
        }
    }

    @Override
    protected void doGet(HttpServletRequest request, HttpServletResponse response)
            throws ServletException, IOException {

        String action = request.getParameter("action");

        if ("logout".equals(action)) {
            HttpSession session = request.getSession(false);
            if (session != null) {
                session.invalidate();
            }
            response.sendRedirect("admin_login.html");
        } else {
            response.sendRedirect("admin_login.html");
        }
    }
}
