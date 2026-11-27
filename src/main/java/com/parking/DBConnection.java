package com.parking;

import java.io.InputStream;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.SQLException;
import java.util.Properties;

public class DBConnection {

    private static String url =
            "jdbc:mysql://localhost:3306/parkingdb" +
                    "?useSSL=false" +
                    "&serverTimezone=Asia/Kolkata" +
                    "&allowPublicKeyRetrieval=true" +
                    "&useUnicode=true" +
                    "&characterEncoding=UTF-8" +
                    "&autoReconnect=true";

    private static String user     = "root";
    private static String password = "your_mysql_password";

    private static boolean driverLoaded = false;
    private static String  driverError  = null;

    static {
        // 1. Load from db.properties if available (kept in .gitignore to protect secrets)
        try (InputStream is = DBConnection.class.getClassLoader().getResourceAsStream("db.properties")) {
            if (is != null) {
                Properties props = new Properties();
                props.load(is);
                if (props.getProperty("db.url") != null)      url = props.getProperty("db.url").trim();
                if (props.getProperty("db.user") != null)     user = props.getProperty("db.user").trim();
                if (props.getProperty("db.password") != null) password = props.getProperty("db.password").trim();
            }
        } catch (Exception ignored) {}

        // 2. Allow environment variable overrides
        if (System.getenv("DB_URL") != null)      url = System.getenv("DB_URL").trim();
        if (System.getenv("DB_USER") != null)     user = System.getenv("DB_USER").trim();
        if (System.getenv("DB_PASSWORD") != null) password = System.getenv("DB_PASSWORD").trim();

        // 3. Load JDBC Driver
        try {
            Class.forName("com.mysql.cj.jdbc.Driver");
            driverLoaded = true;
            System.out.println("[DBConnection] MySQL JDBC Driver loaded OK.");
        } catch (ClassNotFoundException e) {
            driverError = e.getMessage();
            System.err.println("[DBConnection] FATAL: MySQL JDBC Driver not found: " + e.getMessage());
        }
    }

    /**
     * Returns a new Connection, or null on failure.
     * Always check for null before using and close in a finally block.
     */
    public static Connection getConnection() {
        if (!driverLoaded) {
            System.err.println("[DBConnection] Cannot connect — driver failed to load: " + driverError);
            return null;
        }
        try {
            Connection con = DriverManager.getConnection(url, user, password);
            System.out.println("[DBConnection] Connection established successfully.");
            return con;
        } catch (SQLException e) {
            System.err.println("[DBConnection] Connection FAILED!");
            System.err.println("  SQLState : " + e.getSQLState());
            System.err.println("  ErrorCode: " + e.getErrorCode());
            System.err.println("  Message  : " + e.getMessage());

            // Friendly diagnosis printed to server log
            int code = e.getErrorCode();
            if (code == 1045) {
                System.err.println("  DIAGNOSIS: Wrong username or password. Check db.properties or DB_PASSWORD env var.");
            } else if (code == 1049) {
                System.err.println("  DIAGNOSIS: Database 'parkingdb' does not exist. Run the setup SQL script.");
            } else if (code == 0 && e.getSQLState() != null && e.getSQLState().startsWith("08")) {
                System.err.println("  DIAGNOSIS: Cannot reach MySQL server. Is it running on port 3306?");
            }
            return null;
        }
    }
}