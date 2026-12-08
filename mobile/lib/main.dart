import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'core/api_client.dart';
import 'core/app_services.dart';
import 'core/auth_service.dart';
import 'core/session_store.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/common_widgets.dart';
import 'features/auth/auth.dart';
import 'features/account/account_screen.dart';
import 'features/account/edit_profile_screen.dart' show SaveProfile;
import 'features/account/splash_screen.dart';
import 'features/bookings/bookings.dart';
import 'features/driver/driver.dart';
import 'features/home/home_screen.dart';
import 'features/notifications/notifications_screen.dart';
import 'features/ratings/ratings.dart';
import 'features/trips/trips.dart';
import 'features/vehicle/vehicle.dart';

/// Runs the app against the real backend.
void main() => runApp(const RideshareApp());

class RideshareApp extends StatefulWidget {
  final SessionStore store;

  /// Lets tests answer the API calls.
  final http.Client? httpClient;

  const RideshareApp({super.key, this.store = const SecureSessionStore(), this.httpClient});
  @override
  State<RideshareApp> createState() => _RideshareAppState();
}

class _RideshareAppState extends State<RideshareApp> {
  AuthService? _auth;
  TripRepository? _trips;
  DriverRepository? _drivers;
  VehicleApi? _vehicles;
  BookingApi? _bookings;
  RatingApi? _ratings;
  Vehicle? _vehicle;
  String? _baseUrl;
  bool _restoring = true;
  String? _restoreError;

  /// Which screen a signed-out user sees. A new install starts on onboarding.
  _Intro _intro = _Intro.signIn;

  /// Opens home on the Driver tab once, after a new user picks driver.
  bool _startOnDriverTab = false;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  /// Signs the user back in if a refresh token was saved the last time the app ran.
  Future<void> _restoreSession() async {
    final saved = await widget.store.read();
    final baseUrl = saved.baseUrl;
    final refreshToken = saved.refreshToken;
    if (!mounted) return;
    _baseUrl = baseUrl;
    if (baseUrl == null || refreshToken == null) {
      setState(() {
        _restoring = false;
        // No API address was ever saved, so nobody has signed in on this phone yet.
        if (baseUrl == null) _intro = _Intro.onboarding;
      });
      return;
    }

    final auth = AuthService(baseUrl, httpClient: widget.httpClient, store: widget.store);
    try {
      await auth.restore(refreshToken);
      if (!mounted) return;
      setState(() => _restoring = false);
      _signedIn(auth);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _restoring = false;
        // An expired session goes to sign in. A temporary problem should not sign the user out.
        _restoreError = e.isTemporary ? e.message : null;
      });
    }
  }

  void _retryRestore() {
    setState(() {
      _restoring = true;
      _restoreError = null;
    });
    _restoreSession();
  }

  Future<void> _useAnotherAccount() async {
    await widget.store.clearToken();
    if (mounted) setState(() => _restoreError = null);
  }

  void _signedIn(AuthService auth) {
    setState(() {
      _auth = auth;
      _baseUrl = auth.baseUrl;
      _trips = TripRepository(auth.api);
      _drivers = DriverRepository(auth.api);
      _vehicles = VehicleApi(auth.api);
      _bookings = BookingApi(auth.api);
      _ratings = RatingApi(auth.api);
      _vehicle = null;
    });
    if (auth.user?.isDriver ?? false) _checkDriverVehicle();
  }

  /// A new account opens on the side the user picked in the first sign-up step.
  void _signedUp(AuthService auth, StartRole role) {
    _startOnDriverTab = role == StartRole.driver;
    _signedIn(auth);
  }

  void _openSignUp(BuildContext context) {
    final navigator = Navigator.of(context);
    final auth = AuthService(_baseUrl ?? defaultApiBaseUrl(), httpClient: widget.httpClient, store: widget.store);
    navigator.push(
      signUpRoute(
        auth: auth,
        onSignedUp: _signedUp,
        onSignIn: () {
          navigator.popUntil((route) => route.isFirst);
          setState(() => _intro = _Intro.signIn);
        },
      ),
    );
  }

  Future<void> _signOut() async {
    await _auth?.logout();
    setState(() {
      _intro = _Intro.signIn;
      _startOnDriverTab = false;
      _auth = null;
      _trips = null;
      _drivers = null;
      _vehicles = null;
      _bookings = null;
      _ratings = null;
      _vehicle = null;
    });
  }

  /// Loads the driver's approved vehicle for the trips screens. Returns null when there is one,
  /// or a message that explains why the driver cannot create a trip.
  Future<String?> _checkDriverVehicle() async {
    final api = _vehicles;
    if (api == null) return 'Sign in again to load your vehicles.';
    List<Vehicle>? vehicles;
    Object? failure;
    try {
      vehicles = await api.myVehicles();
    } catch (e) {
      failure = e;
    }
    // The driver may have signed out while this was loading.
    if (!mounted || !identical(api, _vehicles)) return 'Sign in again to load your vehicles.';
    final vehicle = vehicles == null ? null : usableVehicle(vehicles);
    setState(() => _vehicle = vehicle);
    if (vehicles == null) return 'Could not load your vehicles: $failure';
    return vehicle == null ? noUsableVehicleMessage(vehicles) : null;
  }

  /// Book on a FIXED-price trip opens the booking screens (SCRUM-304).
  /// Bidding on AUCTION trips comes in Sprint 3.
  Future<void> _bookSegment(BuildContext context, SegmentSelection selection) async {
    final api = _bookings;
    if (api == null) return;
    if (selection.pricingMode == PricingMode.auction) {
      showSnack(context, 'Bidding on auction trips is coming soon.');
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ConfirmBookingScreen(api: api, selection: selection)),
    );
  }

  /// Saves the profile, then rebuilds so Home and Account show the new name at once.
  Future<void> _saveProfile({required String firstName, required String lastName, required String email}) async {
    final auth = _auth;
    if (auth == null) return;
    await auth.updateProfile(firstName: firstName, lastName: lastName, email: email);
    if (mounted) setState(() {});
  }

  /// Registering makes this user a driver on the server, so the app shows the driver tabs too.
  void _becameDriver() {
    final auth = _auth;
    final user = auth?.user;
    if (auth == null || user == null) return;
    setState(() => auth.user = user.copyWith(role: 'DRIVER'));
    _checkDriverVehicle();
  }

  @override
  Widget build(BuildContext context) {
    final user = _auth?.user;
    return MaterialApp(
      title: 'Ride Share',
      debugShowCheckedModeBanner: false,
      // The shared theme from the Figma design system (SCRUM-296).
      theme: AppTheme.light,
      // AppServices sits above the Navigator so every pushed screen can use it.
      builder: (context, child) => _trips == null
          ? child!
          : AppServices(
              trips: _trips!,
              driverVehicleId: _vehicle?.id,
              // AppServices takes off the driver's own seat. The API limits a trip to the vehicle's
              // passengerSeats, which can be fewer than totalSeats - 1, so build the capacity from it.
              vehicleSeatCapacity: _vehicle == null ? null : _vehicle!.passengerSeats + 1,
              checkDriverVehicle: _checkDriverVehicle,
              onBookSegment: _bookSegment,
              child: child!,
            ),
      onGenerateRoute: (settings) => _vehicles == null ? null : vehicleRoute(settings, _vehicles!),
      home: _home(user),
    );
  }

  Widget _home(AppUser? user) {
    if (user != null) {
      return HomeShell(
        startOnDriverTab: _startOnDriverTab,
        user: user,
        drivers: _drivers!,
        onSignOut: _signOut,
        onBecameDriver: _becameDriver,
        onSaveProfile: _saveProfile,
        bookings: _bookings!,
        ratings: _ratings!,
      );
    }
    if (_restoring) return const SplashScreen();
    final error = _restoreError;
    if (error != null) {
      return Scaffold(
        body: SafeArea(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            ErrorView(error: error, onRetry: _retryRestore),
            TextButton(onPressed: _useAnotherAccount, child: const Text('Sign in with another account')),
          ]),
        ),
      );
    }
    switch (_intro) {
      case _Intro.onboarding:
        return OnboardingScreen(onFinished: () => setState(() => _intro = _Intro.getStarted));
      case _Intro.getStarted:
        return Builder(
          builder: (context) => GetStartedScreen(
            onGetStarted: () => _openSignUp(context),
            onSignIn: () => setState(() => _intro = _Intro.signIn),
          ),
        );
      case _Intro.signIn:
        break;
    }
    return LoginScreen(
      onSignedIn: _signedIn,
      onSignedUp: _signedUp,
      store: widget.store,
      initialBaseUrl: _baseUrl,
      httpClient: widget.httpClient,
    );
  }
}

enum _Intro { onboarding, getStarted, signIn }

class HomeShell extends StatefulWidget {
  final AppUser user;

  /// Opens on the Driver tab instead of Home.
  final bool startOnDriverTab;
  final DriverRepository drivers;
  final Future<void> Function() onSignOut;
  final VoidCallback onBecameDriver;
  final SaveProfile onSaveProfile;
  final BookingApi bookings;
  final RatingApi ratings;
  const HomeShell({
    super.key,
    required this.user,
    required this.drivers,
    required this.onSignOut,
    required this.onBecameDriver,
    required this.onSaveProfile,
    required this.bookings,
    required this.ratings,
    this.startOnDriverTab = false,
  });
  @override
  State<HomeShell> createState() => _HomeShellState();
}

/// The bottom tabs. Passengers get Notifications where the driver side has its tabs.
enum _Tab { home, myTrips, search, driver, notifications, account }

class _HomeShellState extends State<HomeShell> {
  late _Tab _tab = widget.startOnDriverTab && widget.user.showsDriverSide ? _Tab.driver : _Tab.home;

  /// The tabs this user sees, in order.
  List<_Tab> get _tabs {
    final user = widget.user;
    if (!user.showsDriverSide) return const [_Tab.home, _Tab.search, _Tab.notifications, _Tab.account];
    return [_Tab.home, if (user.isDriver) _Tab.myTrips, _Tab.search, _Tab.driver, _Tab.account];
  }

  void _go(_Tab tab) => setState(() => _tab = tab);

  /// Passengers have no Driver tab, so Account opens the driver form as its own page.
  void _openDriverPage() => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DriverHomeScreen(repository: widget.drivers, onBecameDriver: widget.onBecameDriver),
        ),
      );

  void _openBookings() => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => MyBookingsScreen(api: widget.bookings)),
      );

  Widget _page(_Tab tab) {
    final user = widget.user;
    final driverSide = user.showsDriverSide;
    return switch (tab) {
      _Tab.home => HomeScreen(
          user: user,
          onFindRide: () => _go(_Tab.search),
          onOpenDriver: driverSide ? () => _go(_Tab.driver) : null,
          onOpenBookings: _openBookings,
          onOpenMyTrips: user.isDriver ? () => _go(_Tab.myTrips) : null,
          onOpenAccount: () => _go(_Tab.account),
        ),
      _Tab.myTrips => const DriverTripsScreen(),
      _Tab.search => const SearchTripsScreen(),
      _Tab.driver => DriverHomeScreen(repository: widget.drivers, onBecameDriver: widget.onBecameDriver),
      _Tab.notifications => const NotificationsScreen(),
      _Tab.account => AccountScreen(
          user: user,
          onSaveProfile: widget.onSaveProfile,
          onSignOut: widget.onSignOut,
          onOpenDriver: user.role == 'ADMIN'
              ? null
              : driverSide
                  ? () => _go(_Tab.driver)
                  : _openDriverPage,
          onRateTrips: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => PendingRatingsScreen(api: widget.ratings)),
          ),
          onOpenRatings: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ReceivedRatingsScreen(api: widget.ratings, userId: user.id),
            ),
          ),
          onOpenBookings: _openBookings,
        ),
    };
  }

  static NavigationDestination _destination(_Tab tab) => switch (tab) {
        _Tab.home => const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
        _Tab.myTrips => const NavigationDestination(icon: Icon(Icons.directions_car), label: 'My trips'),
        _Tab.search => const NavigationDestination(icon: Icon(Icons.search), label: 'Find a ride'),
        _Tab.driver => const NavigationDestination(icon: Icon(Icons.badge_outlined), label: 'Driver'),
        _Tab.notifications => const NavigationDestination(
            icon: Icon(Icons.notifications_none),
            selectedIcon: Icon(Icons.notifications),
            label: 'Notifications',
          ),
        _Tab.account => const NavigationDestination(
            icon: Icon(Icons.account_circle_outlined),
            selectedIcon: Icon(Icons.account_circle),
            label: 'Account',
          ),
      };

  @override
  Widget build(BuildContext context) {
    final tabs = _tabs;
    // A tab can go away, as when a passenger becomes a driver, so fall back to Home.
    final index = tabs.contains(_tab) ? tabs.indexOf(_tab) : 0;
    return Scaffold(
      body: IndexedStack(index: index, children: [for (final tab in tabs) _page(tab)]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => _go(tabs[i]),
        destinations: [for (final tab in tabs) _destination(tab)],
      ),
    );
  }
}
