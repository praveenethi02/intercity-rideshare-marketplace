# UI evidence (SCRUM-306)

Screenshots of the mobile app and the admin web, as evidence of the UI/UX work.

**All data in these screenshots is made-up test data.** No real users, phone numbers, NICs or
vehicles appear. The phone numbers are in the `0700 00x xxx` range, and the document and photo
images are plain placeholders.

## How they were taken

- Backend: `npm run demo` in `backend/`. It starts the API on port 4000 with an in-process
  database and fills it with the test data in `backend/scripts/lib/demo-seed.js`. Nothing is
  read from or written to a real database.
- Admin web: `npm run dev` in `admin/` (port 3000), in a 1280 × 800 browser window.
- Mobile app: the Flutter web build, `flutter run -d web-server --web-port 3001` in `mobile/`,
  in a 390 × 844 phone-sized window. The screens are the same as on Android.

To sign in to the demo yourself:

| App | Phone | Password | Role |
|---|---|---|---|
| Admin web | 0700000001 | DemoAdmin1 | Admin |
| Mobile | 0700000101 | Demo1234 | Driver (Kasun Perera) |
| Mobile | 0700000201 | Demo1234 | Passenger (Dilani Wickramasinghe) |

These accounts exist only in the demo server's memory and disappear when it stops.

## Mobile app

`before/` and `after/` 01 to 08 compare the first screens before and after the UI redesign.
`after/` 09 onwards show the main passenger and driver flows.

### Before and after the redesign

| Screen | Before | After |
|---|---|---|
| Sign in | [before](before/01-sign-in.jpg) | [after](after/01-sign-in.jpg) |
| Home | [before](before/02-home.jpg) | [after](after/02-home.jpg) |
| Find a ride | [before](before/03-find-a-ride.jpg) | [after](after/03-find-a-ride.jpg) |
| My trips | [before](before/04-my-trips.jpg) | [after](after/04-my-trips.jpg) |
| Driver | [before](before/05-driver.jpg) | [after](after/05-driver.jpg) |
| My vehicles | [before](before/06-my-vehicles.jpg) | [after](after/06-my-vehicles.jpg) |
| Sign-out dialog | | [after](after/07-sign-out-dialog.jpg) |
| Account | | [after](after/08-account.jpg) |

### Passenger flow

| # | Screen | Shows |
|---|---|---|
| 09 | [Home](after/09-home-passenger.jpg) | Greeting, search box, quick actions and popular routes |
| 10 | [Find a ride](after/10-find-a-ride-filled.jpg) | Colombo Fort to Kandy, date, seats, price type and pickup distance |
| 11 | [Search results](after/11-search-results.jpg) | Two rides with time, price, driver, seats left and distance |
| 12 | [Ride details](after/12-ride-details.jpg) | Pickup time, price, verified driver and vehicle |
| 13 | [Confirm booking](after/13-confirm-booking.jpg) | Trip, seats and total before booking |
| 14 | [Booking confirmed](after/14-booking-confirmed.jpg) | Booking reference to show the driver |
| 15 | [My bookings: upcoming](after/15-my-bookings-upcoming.jpg) | Confirmed bookings with a cancel button |
| 16 | [My bookings: past](after/16-my-bookings-past.jpg) | Completed trips |
| 17 | [Rate a trip](after/17-rate-trip.jpg) | Star rating and review for the driver |

### Driver flow

| # | Screen | Shows |
|---|---|---|
| 18 | [Home](after/18-home-driver.jpg) | Driver home with My trips and a prompt to publish a trip |
| 19 | [Driver hub](after/19-driver-hub.jpg) | Verification status, vehicles, documents, profile, earnings, history |
| 20 | [Earnings](after/20-driver-earnings-chart.jpg) | Seat earnings by month (SCRUM-45) and the earnings summary |
| 21 | [My trips](after/21-driver-my-trips.jpg) | Upcoming published trips |
| 22 | [Trip](after/22-driver-trip-seats.jpg) | Route stops and seats taken on each part of the route |

## Admin web

| # | Screen | Shows |
|---|---|---|
| 01 | [Log in](admin/01-login.jpg) | Admin sign-in |
| 02 | [Dashboard](admin/02-dashboard.jpg) | User, driver and vehicle counts, items to review, newest users |
| 03 | [Users](admin/03-users.jpg) | Search and filter all accounts |
| 04 | [Drivers: pending](admin/04-drivers-pending.jpg) | Verification queue |
| 05 | [Driver review](admin/05-driver-review.jpg) | Driver details and uploaded documents |
| 06 | [Driver review: decision](admin/06-driver-review-decision.jpg) | Approve or reject, and the account status |
| 07 | [Drivers: approved](admin/07-drivers-approved.jpg) | Approved drivers |
| 08 | [Suspended driver](admin/08-driver-suspended.jpg) | Suspended account with Activate and Deactivate (SCRUM-47) |
| 09 | [Vehicles](admin/09-vehicles.jpg) | All vehicles with their verification status |
| 10 | [Vehicle review](admin/10-vehicle-review.jpg) | Vehicle details, owner and documents to accept or reject |
| 11 | [Bookings](admin/11-bookings.jpg) | All bookings with passenger, ride, price and status |
| 12 | [Booking details](admin/12-booking-detail.jpg) | One booking, its trip and the passenger's part of the route |
