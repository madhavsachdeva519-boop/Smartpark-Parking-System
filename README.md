# SmartPark

**Hourly parking reservations for two-wheelers and four-wheelers, built with Java, JSP, and MySQL.**

![SmartPark home screen with the words “Park Smart. Park Fast.” over a parking garage](docs/screenshots/home.png)

A space can be free right now and already reserved for tonight. SmartPark gives drivers two views of the same lot. The map helps them find a space, and the hourly grid shows when they can use it. Staff use a separate dashboard to manage the lot and record arrivals and departures.

[Visual tour](#visual-tour) · [Screenshots gallery](#screenshots-gallery) · [Booking workflow](#booking-workflow) · [Staff workflow](#staff-workflow) · [Pricing](#pricing) · [Run locally](#run-locally) · [Inside the project](#inside-the-project)

## Visual tour

### Find a space

The map below shows **20 spaces**. Slots **1–10** are for two-wheelers and **11–20** are for four-wheelers. Look at slot **#2**. Its blue outline and **22:00** label mark an upcoming reservation. The grey **#14** is blocked by staff.

![Parking map with an upcoming reservation on slot 2, a blocked slot 14, and eighteen free spaces](docs/screenshots/parking-map.png)

### Pick the hours

After signing in, open **Book a Slot**, choose a vehicle type, then select a numbered space. Pick today or a date up to **seven days ahead**. The 24-hour grid shows which hours are free, already booked, or yours. In this example, slot **#2** has a reservation from **22:00 to 23:00**, while slot **#3** is selected for a new booking.

![Booking screen with existing reservations on the left and a date picker and hourly grid for the selected space on the right](docs/screenshots/slot-selection.png)

### Review the booking and find it again

Choose **Proceed to Payment**, review the date and hours, enter a name, and select **Confirm & Book**. Checkout is simulated. The browser creates a QR receipt with the booking reference, slot, time window, and amount.

**Select Go to Dashboard to save the reservation.** This button submits the booking for the server’s availability check. After a successful save, **Current Bookings** lists the reservation and its release time. **History** keeps the record for later.

<details>
<summary>See the five-hour booking review and an upcoming reservation</summary>

**Booking review** · Slot #3 is selected for five hours, from 10:00 to 15:00.

<img src="docs/screenshots/review-window.png" width="440" alt="Booking review for a two-wheeler in slot 3 from 10:00 to 15:00">

**Current bookings** · A separate reservation for slot #2 is marked Upcoming and lists its 23:00 release time.

![Current bookings row for slot 2 from 22:00 to 23:00](docs/screenshots/current-booking.png)

</details>

---

## Screenshots gallery

All screenshots from the application are archived in the [`docs/screenshots/`](docs/screenshots/) folder:

| Screen | Preview | Description |
| --- | --- | --- |
| **Home Page** | [![Home Full](docs/screenshots/home-full.png)](docs/screenshots/home-full.png) | Landing page with 3D parking garage backdrop |
| **User Dashboard** | [![Dashboard Full](docs/screenshots/dashboard-full.png)](docs/screenshots/dashboard-full.png) | Real-time map, active bookings & history |
| **Slot Selection** | [![Slot Selection Full](docs/screenshots/slot-selection-full.png)](docs/screenshots/slot-selection-full.png) | Interactive 24-hour time-slot availability grid |
| **Confirm Modal** | [![Confirm Booking Modal](docs/screenshots/confirm-booking-modal.png)](docs/screenshots/confirm-booking-modal.png) | Price breakdown & payer name input |
| **QR Code Pass** | [![Booking Confirmed QR](docs/screenshots/booking-confirmed-qr.png)](docs/screenshots/booking-confirmed-qr.png) | Instant digital QR pass for gate check-in |
| **Sign In** | [![User Login](docs/screenshots/login.png)](docs/screenshots/login.png) | Account login with admin portal link |
| **Sign Up** | [![Create Account](docs/screenshots/signup.png)](docs/screenshots/signup.png) | Free registration with SHA-256 password hashing |
| **Help & FAQ** | [![Help & FAQ](docs/screenshots/help-faq.png)](docs/screenshots/help-faq.png) | Booking instructions, rules & dynamic pricing table |
| **FAQ & Contact** | [![FAQ Contact](docs/screenshots/faq-contact.png)](docs/screenshots/faq-contact.png) | Frequently asked questions accordion & support info |
| **Features** | [![Features](docs/screenshots/features.png)](docs/screenshots/features.png) | Real-time tracking, instant booking highlights |

---

## Booking workflow

The grid helps the driver choose a time. The server checks again on submission because another booking or a staff action can change availability while the driver reviews the price.

```mermaid
flowchart TD
    A["Select a slot, date, and hours"] --> B["Review price and confirm"]
    B --> C["Browser displays QR receipt"]
    C --> D["Go to Dashboard submits the booking"]
    D --> E{"Slot blocked or time overlaps?"}
    E -->|Yes| F["Show booking error"]
    F --> A
    E -->|No| G["Save reservation in MySQL"]
    G --> H["View current bookings"]
```

For a reservation from **10:00 to 15:00**, a new request starting at **14:00** overlaps. A request starting at **15:00** can use the same space if the next window is free. This is why a partially booked slot can still accept reservations.

## Staff workflow

Staff can filter bookings by time or check-in status, inspect a user’s booking activity, and take a space out of service. The diagram follows the **slot status** through a visit and a maintenance block.

```mermaid
stateDiagram-v2
    [*] --> Available
    Available --> Occupied: Booking saved
    Occupied --> CheckedIn: Staff check in driver
    CheckedIn --> Available: Staff check out driver
    Available --> Blocked: Staff block slot
    Blocked --> Available: Staff reopen slot
    Occupied --> Available: Staff release slot
```

The map also reads reservation start and end times to distinguish a vehicle due later from one due now. When the driver dashboard loads, it runs the expiry check for occupied or checked-in spaces whose booking window has ended.

## Pricing

| Vehicle | First hour | Each additional hour | Security deposit for a future date |
| --- | ---: | ---: | ---: |
| Two-wheeler | ₹30 | ₹5 | ₹60 |
| Four-wheeler | ₹50 | ₹10 | ₹100 |

**What does a five-hour stay cost today?** For the 10:00–15:00 window in the tour, a two-wheeler costs **₹50** (₹30 + 4 × ₹5). A four-wheeler costs **₹90** (₹50 + 4 × ₹10). When a driver chooses a future date, the booking form also shows the deposit, booking fee, and total before confirmation.

## Run locally

Use **JDK 17**, **Maven 3.9.x**, and a running **MySQL 8** server. Run the commands from the directory that contains `pom.xml`.

### 1. Initialize the database

Start the MySQL client with an account that can create a database, tables, and stored procedures. For a local installation using the MySQL root account, use this command.

```sh
mysql -u root -p
```

Run the setup script at the MySQL prompt.

```sql
SOURCE src/main/resources/db_setup.sql
```

The script creates `parkingdb` and seeds slots **1–10** for two-wheelers and **11–20** for four-wheelers. Enter `exit` to return to your terminal.

### 2. Configure the database connection

Copy `src/main/resources/db.properties.example` to `src/main/resources/db.properties`. Set `db.user` and `db.password` to your local MySQL credentials. Adjust `db.url` if your database runs on a different host or port.

You can also set `DB_URL`, `DB_USER`, and `DB_PASSWORD` in the environment that starts Maven. Each environment variable overrides its corresponding file setting. The project’s `.gitignore` excludes the local `db.properties` file.

### 3. Start SmartPark

```sh
mvn jetty:run
```

Open the [driver home page](http://localhost:8080/SmartPark/) to create an account, or open the [admin sign-in page](http://localhost:8080/SmartPark/admin_login.html) for the staff dashboard. The local demo’s admin login is defined in `AdminLoginServlet.java`.

To build the deployable WAR, run `mvn clean package`. Maven writes the result to `target/SmartPark.war`.

## Inside the project

Jetty serves the HTML and JSP pages. JavaScript in the driver dashboard requests hourly availability and builds the QR receipt with QRCode.js. Jakarta servlets handle sign-in and booking submissions, while the JSP dashboards also read from MySQL through JDBC.

| If you want to understand… | Start here |
| --- | --- |
| Java 17, Jakarta Servlet 5.0, JSP 3.0, Jetty 11, and WAR packaging | [Maven configuration](pom.xml) |
| How registration, sessions, and staff sign-in work | [Java servlet package](src/main/java/com/parking/) |
| How the hourly grid, price panel, and QR receipt work | [Driver dashboard](src/main/webapp/parking.jsp) |
| How the server checks for overlapping reservations | [Booking servlet](src/main/java/com/parking/BookSlotServlet.java) |
| How staff record arrivals, departures, and maintenance blocks | [Staff dashboard](src/main/webapp/admin.jsp) and [admin actions](src/main/java/com/parking/AdminActionServlet.java) |
| How database settings are loaded and overridden | [JDBC connection configuration](src/main/java/com/parking/DBConnection.java) |

### What the database remembers

| Table | What it answers |
| --- | --- |
| `users` | Which account owns a reservation? |
| `parking_slots` | Which vehicle type fits here, and what is the slot’s current status? |
| `booking_history` | Who reserved this slot, for which hours, at what amount, and when did staff record check-in or check-out? |

Each booking record carries a user ID and a slot ID. A single slot can therefore have several reservations on one date, each with its own start and end time. [Database schema and seed data](src/main/resources/db_setup.sql)
