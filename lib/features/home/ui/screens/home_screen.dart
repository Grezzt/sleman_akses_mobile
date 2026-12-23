import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:sleman_akses_mobile/core/services/push_notification_service.dart';
import 'package:sleman_akses_mobile/core/theme/app_theme.dart';
import 'package:sleman_akses_mobile/core/widgets/system_response_dialog.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:sleman_akses_mobile/features/home/ui/screens/facility_detail_screen.dart';

import 'package:provider/provider.dart';

import '../../../report/ui/screens/report_history_screen.dart';
import '../../../auth/logic/auth_controller.dart';
import '../../../profile/ui/screens/profile_tab.dart';
import '../../../article/ui/screens/article_tab.dart';
import '../../../notification/logic/notification_controller.dart';
import '../../../notification/ui/screens/notification_screen.dart';
import '../../data/datasources/home_remote_data_source.dart';
import '../../data/home_repository.dart';
import '../../data/models/facility_category.dart';
import '../../data/models/map_facility.dart';
import '../../data/models/map_location.dart';
import '../../data/models/navigation_step.dart';
import '../../data/services/osrm_routing_service.dart';
import '../../../../core/services/voice_guidance_service.dart';
import '../widgets/nav_top_maneuver_bar.dart';
import '../widgets/nav_bottom_control_bar.dart';
import '../widgets/route_summary_card.dart';
import '../../logic/home_controller.dart';

final GlobalKey<HomeScreenState> homeScreenKey = GlobalKey<HomeScreenState>();

class HomeScreen extends StatefulWidget {
  HomeScreen({Key? key}) : super(key: homeScreenKey);

  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> {
  late final HomeController _controller;
  int _selectedIndex = 0;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  final MapController _mapController = MapController();
  LatLng? _deviceLocation;
  bool _isLocating = false;
  Timer? _debounce;

  // Live Navigation & Routing State
  final OsrmRoutingService _routingService = OsrmRoutingService();
  final VoiceGuidanceService _voiceService = VoiceGuidanceService();
  bool _isLiveNavigating = false;
  bool _isRoutePreview = false;
  RouteData? _currentRoute;
  int _currentStepIndex = 0;
  MapLocation? _activeNavTarget;
  bool _followCamera = true;
  bool _voiceEnabled = true;
  String _lastSpokenInstruction = '';
  StreamSubscription<Position>? _positionStreamSub;
  double _distanceToActiveStepMeters = 0;
  double _remainingDistanceToDestMeters = 0;

  @override
  void initState() {
    super.initState();
    _controller = HomeController(HomeRepository(HomeRemoteDataSource()));
    _controller.load();
    _requestAndFetchLocation(moveCamera: true, zoom: 14.0);

    // Fetch profile data & daftarkan device token push notification
    Future.microtask(() {
      if (mounted) {
        context.read<AuthController>().fetchProfile();
        context.read<NotificationController>().load(silent: true);
        PushNotificationService().registerDeviceTokenIfAuthenticated();
      }
    });
    PushNotificationService().foregroundMessageTick.addListener(
      _handleForegroundPush,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      PushNotificationService().flushPendingNavigation();
    });
  }

  void _handleForegroundPush() {
    if (!mounted) return;
    context.read<NotificationController>().load(silent: true);
  }

  @override
  void dispose() {
    PushNotificationService().foregroundMessageTick.removeListener(
      _handleForegroundPush,
    );
    _debounce?.cancel();
    _positionStreamSub?.cancel();
    _voiceService.stop();
    _searchController.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: SafeArea(
        child: IndexedStack(
          index: _selectedIndex,
          children: [
            _buildExploreTab(context),
            _buildFacilitiesTab(context),
            const ArticleTab(),
            ReportHistoryScreen(key: reportHistoryKey),
            ProfileTab(key: profileTabKey),
          ],
        ),
      ),
      bottomNavigationBar: _isLiveNavigating
          ? null
          : NavigationBar(
              selectedIndex: _selectedIndex,
              onDestinationSelected: (index) {
                setState(() {
                  _selectedIndex = index;
                });
                if (index == 3) {
                  reportHistoryKey.currentState?.refresh();
                }
                if (index == 4) {
                  profileTabKey.currentState?.reload();
                }
              },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: 'Explore',
          ),
          NavigationDestination(
            icon: Icon(Icons.accessible),
            selectedIcon: Icon(Icons.accessible),
            label: 'Fasilitas',
          ),
          NavigationDestination(
            icon: Icon(Icons.newspaper_outlined),
            selectedIcon: Icon(Icons.newspaper),
            label: 'Berita',
          ),
          NavigationDestination(
            icon: Icon(Icons.history),
            selectedIcon: Icon(Icons.history),
            label: 'Riwayat',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  void openHistoryTab() {
    setState(() {
      _selectedIndex = 3;
    });
    reportHistoryKey.currentState?.refresh();
  }

  void openLocationOnMap(double lat, double lng) {
    setState(() {
      _selectedIndex = 0; // Explore tab
    });

    // We need to wait for the map to be rendered before moving the camera
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _mapController.move(LatLng(lat, lng), 16.5);

      // Find the location in the list to show details
      try {
        final loc = _controller.locations.value.firstWhere(
          (l) => l.latitude == lat && l.longitude == lng,
        );
        _showLocationDetails(context, loc);
      } catch (e) {
        // Handle if location not found
      }
    });
  }

  Widget _buildExploreTab(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _controller.isLoading,
      builder: (context, isLoading, _) {
        return ValueListenableBuilder<String?>(
          valueListenable: _controller.errorMessage,
          builder: (context, errorMessage, __) {
            if (isLoading) {
              return const Center(child: CircularProgressIndicator());
            }

            if (errorMessage != null) {
              return _buildErrorState(context, errorMessage);
            }

            return ValueListenableBuilder<List<MapLocation>>(
              valueListenable: _controller.locations,
              builder: (context, locations, ___) {
                return ValueListenableBuilder<List<FacilityCategory>>(
                  valueListenable: _controller.categories,
                  builder: (context, categories, ____) {
                    final mapTilerKey = dotenv.env['MAPTILER_KEY'] ?? '';
                    if (mapTilerKey.isEmpty) {
                      return _buildErrorState(
                        context,
                        'MAPTILER_KEY belum di-set pada .env',
                      );
                    }

                    if (locations.isEmpty) {
                      return _buildEmptyState(
                        context,
                        'Belum ada fasilitas dipublikasikan.',
                      );
                    }

                    final filteredLocations = _controller.filterLocations(
                      locations,
                      categories,
                    );
                    final searchedLocations = _applySearchFilter(
                      filteredLocations,
                      _searchQuery,
                    );
                    final selectedCategoryName = _resolveSelectedCategoryName(
                      categories,
                    );

                    return Stack(
                      children: [
                        FlutterMap(
                          mapController: _mapController,
                          options: MapOptions(
                            initialCenter: _resolveInitialCenter(locations),
                            initialZoom: 13.2,
                            interactionOptions: const InteractionOptions(
                              flags: InteractiveFlag.all,
                            ),
                            onPositionChanged: (position, hasGesture) {
                              if (hasGesture && _isLiveNavigating) {
                                setState(() {
                                  _followCamera = false;
                                });
                              }
                            },
                          ),
                          children: [
                            TileLayer(
                              urlTemplate:
                                  'https://api.maptiler.com/maps/streets-v2/{z}/{x}/{y}.png?key=$mapTilerKey',
                              userAgentPackageName: 'id.sleman.akses',
                            ),
                            if (_currentRoute != null)
                              PolylineLayer(
                                polylines: [
                                  // Outer black border (Neobrutalism)
                                  Polyline(
                                    points: _currentRoute!.points,
                                    strokeWidth: 7.0,
                                    color: const Color(0xFF0F0F0F),
                                  ),
                                  // Inner primary green line
                                  Polyline(
                                    points: _currentRoute!.points,
                                    strokeWidth: 4.0,
                                    color: AppTheme.primary,
                                  ),
                                ],
                              ),
                            if (_deviceLocation != null)
                              MarkerLayer(markers: [_buildDeviceMarker()]),
                            MarkerLayer(
                              markers: _buildMarkers(
                                context,
                                searchedLocations,
                                selectedCategoryName,
                              ),
                            ),
                          ],
                        ),
                        // TOP HUD: Jika sedang navigasi, gantikan Search Row + Chips dengan NavTopManeuverBar
                        Positioned(
                          top: 16,
                          left: 16,
                          right: 16,
                          child: _isLiveNavigating
                              ? NavTopManeuverBar(
                                  step: (_currentRoute != null &&
                                          _currentRoute!.steps.isNotEmpty &&
                                          _currentStepIndex <
                                              _currentRoute!.steps.length)
                                      ? _currentRoute!.steps[_currentStepIndex]
                                      : null,
                                  distanceToStepMeters:
                                      _distanceToActiveStepMeters,
                                  onStop: _stopNavigation,
                                )
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _buildSearchRow(context),
                                    const SizedBox(height: 12),
                                    _buildCategoryChips(context, categories),
                                  ],
                                ),
                        ),
                        // BOTTOM HUD: Live Navigasi -> NavBottomControlBar; Preview -> RouteSummaryCard; Normal -> FABs
                        if (_isLiveNavigating)
                          Positioned(
                            left: 16,
                            right: 16,
                            bottom: 16,
                            child: NavBottomControlBar(
                              destinationName: _activeNavTarget?.placeName ??
                                  'Fasilitas Publik',
                              remainingDistanceMeters:
                                  _remainingDistanceToDestMeters,
                              followCamera: _followCamera,
                              voiceEnabled: _voiceEnabled,
                              onRecenter: () {
                                setState(() {
                                  _followCamera = true;
                                });
                                if (_deviceLocation != null) {
                                  _mapController.move(_deviceLocation!, 17.5);
                                }
                              },
                              onToggleVoice: () {
                                setState(() {
                                  _voiceEnabled = !_voiceEnabled;
                                  _voiceService.toggleEnabled();
                                });
                              },
                              onStop: _stopNavigation,
                            ),
                          )
                        else if (_isRoutePreview && _currentRoute != null)
                          Positioned(
                            left: 16,
                            right: 16,
                            bottom: 16,
                            child: RouteSummaryCard(
                              routeData: _currentRoute!,
                              onStartLiveNav: _startLiveNavigation,
                              onClose: _clearRoute,
                            ),
                          )
                        else
                          Positioned(
                            right: 16,
                            bottom: 16,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FloatingActionButton.small(
                                  heroTag: 'fab-location',
                                  backgroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  onPressed: () {
                                    _requestAndFetchLocation(moveCamera: true);
                                  },
                                  child: _isLocating
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.5,
                                            color: AppTheme.primary,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.my_location,
                                          color: AppTheme.primary,
                                        ),
                                ),
                                const SizedBox(height: 12),
                                Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(16),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: AppTheme.secondary,
                                        blurRadius: 0,
                                        offset: Offset(4, 4),
                                      ),
                                    ],
                                  ),
                                  child: FloatingActionButton(
                                    heroTag: 'fab-report',
                                    elevation: 0,
                                    backgroundColor: AppTheme.primary,
                                    foregroundColor: AppTheme.surface,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    onPressed: () async {
                                      await Navigator.pushNamed(
                                        context,
                                        '/report/create',
                                      );
                                      _controller
                                          .load(); // Refresh data after returning
                                    },
                                    child: const Icon(Icons.add),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildFacilitiesTab(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _controller.isLoading,
      builder: (context, isLoading, _) {
        return ValueListenableBuilder<String?>(
          valueListenable: _controller.errorMessage,
          builder: (context, errorMessage, __) {
            if (isLoading) {
              return const Center(child: CircularProgressIndicator());
            }

            if (errorMessage != null) {
              return _buildErrorState(context, errorMessage);
            }

            return ValueListenableBuilder<List<MapLocation>>(
              valueListenable: _controller.locations,
              builder: (context, locations, ___) {
                return ValueListenableBuilder<List<FacilityCategory>>(
                  valueListenable: _controller.categories,
                  builder: (context, categories, ____) {
                    if (locations.isEmpty) {
                      return _buildEmptyState(
                        context,
                        'Belum ada fasilitas dipublikasikan.',
                      );
                    }

                    final filteredLocations = _controller.filterLocations(
                      locations,
                      categories,
                    );
                    final searchedLocations = _applySearchFilter(
                      filteredLocations,
                      _searchQuery,
                    );

                    // Task 6: Urutkan berdasarkan jarak terdekat dari posisi user (LBS Haversine)
                    final sortedLocations = List<MapLocation>.from(searchedLocations);
                    if (_deviceLocation != null) {
                      sortedLocations.sort((a, b) {
                        final distA = Geolocator.distanceBetween(
                          _deviceLocation!.latitude,
                          _deviceLocation!.longitude,
                          a.latitude,
                          a.longitude,
                        );
                        final distB = Geolocator.distanceBetween(
                          _deviceLocation!.latitude,
                          _deviceLocation!.longitude,
                          b.latitude,
                          b.longitude,
                        );
                        return distA.compareTo(distB);
                      });
                    }

                    return Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildSearchRow(context),
                              const SizedBox(height: 12),
                              _buildCategoryChips(context, categories),
                            ],
                          ),
                        ),
                        Expanded(
                          child: sortedLocations.isEmpty
                              ? _buildEmptyState(
                                  context,
                                  'Fasilitas tidak ditemukan.',
                                )
                              : RefreshIndicator(
                                  onRefresh: _controller.load,
                                  color: AppTheme.primary,
                                  child: ListView.builder(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 8,
                                    ),
                                    itemCount: sortedLocations.length,
                                    itemBuilder: (context, index) {
                                      final location = sortedLocations[index];
                                      return _buildFacilityCard(
                                        context,
                                        location,
                                        index: index,
                                      );
                                    },
                                  ),
                                ),
                        ),
                      ],
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildFacilityCard(
    BuildContext context,
    MapLocation location, {
    int index = -1,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final photoUrls = location.photoUrl.isNotEmpty
        ? location.photoUrl.split(',')
        : [];

    double? distMeters;
    if (_deviceLocation != null) {
      distMeters = Geolocator.distanceBetween(
        _deviceLocation!.latitude,
        _deviceLocation!.longitude,
        location.latitude,
        location.longitude,
      );
    }

    String? formattedDist;
    if (distMeters != null) {
      formattedDist = distMeters < 1000
          ? '${distMeters.round()} m'
          : '${(distMeters / 1000).toStringAsFixed(1)} km';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: AppTheme.border,
            offset: Offset(4, 4),
            blurRadius: 0,
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showLocationDetails(context, location),
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(16),
                ),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: photoUrls.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: photoUrls[0].trim(),
                          fit: BoxFit.cover,
                          errorWidget: (_, __, ___) => _buildPlaceholderImage(),
                        )
                      : _buildPlaceholderImage(),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            location.placeName,
                            style: textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: colorScheme.primary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (formattedDist != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: index == 0
                                  ? AppTheme.secondary
                                  : AppTheme.background,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: index == 0
                                    ? AppTheme.primary
                                    : AppTheme.border,
                                width: 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  index == 0 ? Icons.stars : Icons.near_me,
                                  size: 12,
                                  color: AppTheme.primary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  index == 0
                                      ? 'Terdekat • $formattedDist'
                                      : formattedDist,
                                  style: TextStyle(
                                    color: AppTheme.primary,
                                    fontWeight: index == 0
                                        ? FontWeight.bold
                                        : FontWeight.w600,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(width: 6),
                        if (location.status.isNotEmpty)
                          _buildBadge(
                            label: _statusLabel(location.status),
                            background: _statusColor(
                              colorScheme,
                              location.status,
                            ),
                            foreground: colorScheme.onPrimary,
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on,
                          size: 16,
                          color: AppTheme.textMuted,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            location.address,
                            style: textTheme.bodySmall?.copyWith(
                              color: AppTheme.textMuted,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (location.facilities
                        .where((f) => f.available)
                        .isNotEmpty)
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: location.facilities
                            .where((f) => f.available)
                            .map(
                              (f) => Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: colorScheme.primary.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _resolveFacilityIcon(f.category),
                                      size: 14,
                                      color: colorScheme.primary,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      f.category,
                                      style: textTheme.bodySmall?.copyWith(
                                        color: colorScheme.primary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                            .toList(),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPlaceholderImage() {
    return Container(
      color: Colors.black12,
      alignment: Alignment.center,
      child: const Icon(Icons.image_not_supported, color: Colors.black54),
    );
  }

  Widget _buildErrorState(BuildContext context, String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _controller.load,
              child: const Text('Coba lagi'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ),
    );
  }

  Widget _buildCategoryChips(
    BuildContext context,
    List<FacilityCategory> categories,
  ) {
    return ValueListenableBuilder<int?>(
      valueListenable: _controller.selectedCategoryId,
      builder: (context, selectedId, _) {
        final colorScheme = Theme.of(context).colorScheme;
        final chipItems = <FacilityCategory?>[null, ...categories];

        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: chipItems.map((category) {
              final isSelected =
                  (category?.id == selectedId) ||
                  (category == null && selectedId == null);
              final label = category?.name ?? 'Semua';

              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: isSelected
                        ? const [
                            BoxShadow(
                              color: AppTheme.secondary,
                              offset: Offset(4, 4),
                              blurRadius: 0,
                            ),
                          ]
                        : null,
                  ),
                  child: ChoiceChip(
                    label: Text(label),
                    selected: isSelected,
                    selectedColor: colorScheme.primary,
                    backgroundColor: AppTheme.surface,
                    checkmarkColor: AppTheme.surface,
                    elevation: 0,
                    labelStyle: TextStyle(
                      color: isSelected
                          ? colorScheme.onPrimary
                          : colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                    shape: const StadiumBorder(
                      side: BorderSide(color: Colors.transparent, width: 0),
                    ),
                    onSelected: (_) {
                      _controller.setSelectedCategory(category?.id);
                      setState(() {});
                    },
                  ),
                ),
              );
            }).toList(),
          ),
        );
      },
    );
  }

  List<Marker> _buildMarkers(
    BuildContext context,
    List<MapLocation> locations,
    String selectedCategoryName,
  ) {
    final colorScheme = Theme.of(context).colorScheme;

    return locations.map((location) {
      final iconData = _resolveMarkerIcon(location, selectedCategoryName);
      return Marker(
        point: LatLng(location.latitude, location.longitude),
        width: 48,
        height: 60,
        rotate: true,
        alignment: Alignment.topCenter,
        child: GestureDetector(
          onTap: () => _showLocationDetails(context, location),
          child: Stack(
            alignment: Alignment.topCenter,
            children: [
              Icon(
                Icons.location_on,
                color: colorScheme.primary,
                size: 48,
                shadows: [
                  Shadow(
                    color: Colors.black.withOpacity(0.3),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              Positioned(
                top: 7,
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: colorScheme.surface,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Icon(iconData, color: colorScheme.primary, size: 16),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }).toList();
  }

  Widget _buildSearchRow(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Row(
      children: [
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: BorderRadius.circular(28),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.12),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: TextField(
              controller: _searchController,
              onChanged: (value) {
                if (_debounce?.isActive ?? false) _debounce!.cancel();
                _debounce = Timer(const Duration(milliseconds: 500), () {
                  if (mounted) {
                    setState(() {
                      _searchQuery = value;
                    });
                  }
                });
              },
              decoration: const InputDecoration(
                hintText: 'Cari fasilitas di Sleman...',
                prefixIcon: Icon(Icons.search),
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
              ),
            ),
          ),
        ),
        Consumer<NotificationController>(
          builder: (context, notifications, _) {
            return Stack(
              clipBehavior: Clip.none,
              children: [
                _buildIconActionButton(
                  context,
                  Icons.notifications_none,
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const NotificationScreen(),
                      ),
                    );
                    if (mounted) {
                      if (context.mounted) {
                        context.read<NotificationController>().load(silent: true);
                      }
                    }
                  },
                ),
                if (notifications.unreadCount > 0)
                  Positioned(
                    top: -4,
                    right: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      constraints: const BoxConstraints(minWidth: 18),
                      decoration: BoxDecoration(
                        color: AppTheme.error,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      child: Text(
                        notifications.unreadCount > 99
                            ? '99+'
                            : '${notifications.unreadCount}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(width: 12),
        _buildIconActionButton(
          context, 
          Icons.person_outline,
          onTap: () {
            setState(() {
              _selectedIndex = 4; // 4 is the index of ProfileTab
            });
          },
        ),
      ],
    );
  }

  Widget _buildIconActionButton(BuildContext context, IconData icon, {VoidCallback? onTap}) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: colorScheme.surface,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 8,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(icon, color: colorScheme.primary),
        ),
      ),
    );
  }

  IconData _resolveMarkerIcon(
    MapLocation location,
    String selectedCategoryName,
  ) {
    MapFacility? selectedFacility;
    if (selectedCategoryName.isNotEmpty) {
      selectedFacility = location.facilities.firstWhere(
        (facility) =>
            facility.category.toLowerCase().trim() ==
            selectedCategoryName.toLowerCase().trim(),
        orElse: () =>
            const MapFacility(category: '', iconMarker: '', available: false),
      );
      if (selectedFacility.category.isEmpty) {
        selectedFacility = null;
      }
    }

    final preferredFacility =
        selectedFacility ??
        location.facilities.firstWhere(
          (facility) => facility.available == true,
          orElse: () => location.facilities.isNotEmpty
              ? location.facilities.first
              : const MapFacility(
                  category: '',
                  iconMarker: '',
                  available: false,
                ),
        );

    return _resolveFacilityIcon(preferredFacility.category);
  }

  String _resolveSelectedCategoryName(List<FacilityCategory> categories) {
    final selectedId = _controller.selectedCategoryId.value;
    if (selectedId == null) {
      return '';
    }
    final selected = categories.firstWhere(
      (category) => category.id == selectedId,
      orElse: () => const FacilityCategory(id: -1, name: '', iconMarker: ''),
    );
    return selected.name;
  }

  IconData _resolveFacilityIcon(String category) {
    final normalized = category.toLowerCase().trim();
    if (normalized.contains('ramp')) {
      return Icons.accessible;
    }
    if (normalized.contains('toilet')) {
      return Icons.wc;
    }
    if (normalized.contains('parkir')) {
      return Icons.local_parking;
    }
    if (normalized.contains('lift') || normalized.contains('elevator')) {
      return Icons.elevator;
    }
    return Icons.location_on;
  }

  List<MapLocation> _applySearchFilter(
    List<MapLocation> locations,
    String query,
  ) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) {
      return locations;
    }

    return locations.where((location) {
      final name = location.placeName.toLowerCase();
      final address = location.address.toLowerCase();
      final facilityMatch = location.facilities.any(
        (facility) => facility.category.toLowerCase().contains(normalized),
      );
      return name.contains(normalized) ||
          address.contains(normalized) ||
          facilityMatch;
    }).toList();
  }

  Marker _buildDeviceMarker() {
    final location = _deviceLocation ?? const LatLng(0, 0);
    return Marker(
      point: location,
      width: 46,
      height: 46,
      rotate: true,
      alignment: Alignment.center,
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.primary.withOpacity(0.15),
          shape: BoxShape.circle,
          border: Border.all(color: AppTheme.primary, width: 2),
        ),
        child: const Icon(Icons.navigation, color: AppTheme.primary, size: 22),
      ),
    );
  }

  Future<void> _requestAndFetchLocation({
    bool moveCamera = false,
    double? zoom,
  }) async {
    if (_isLocating) {
      return;
    }

    setState(() {
      _isLocating = true;
    });

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _showLocationError('Aktifkan layanan lokasi untuk melihat posisi.');
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _showLocationError('Izin lokasi ditolak.');
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      final location = LatLng(position.latitude, position.longitude);
      setState(() {
        _deviceLocation = location;
      });

      if (moveCamera) {
        _mapController.move(location, zoom ?? 16.5);
      }
    } catch (_) {
      _showLocationError('Gagal mengambil lokasi perangkat.');
    } finally {
      if (mounted) {
        setState(() {
          _isLocating = false;
        });
      }
    }
  }

  void _showLocationError(String message) {
    if (!mounted) {
      return;
    }

    showDialog(
      context: context,
      builder: (context) => SystemResponseDialog.error(
        title: 'Lokasi Error',
        description: message,
        onButtonPressed: () => Navigator.pop(context),
      ),
    );
  }

  // --- LIVE IN-APP NAVIGATION & OSRM LOGIC ---

  Future<void> startNavigationTo(
    MapLocation location, {
    bool autoStartLive = false,
  }) async {
    setState(() {
      _selectedIndex = 0; // Explore tab
    });

    // Cek ketersediaan lokasi perangkat
    LatLng? origin = _deviceLocation;
    if (origin == null) {
      await _requestAndFetchLocation();
      origin = _deviceLocation;
    }

    if (origin == null) {
      _showGpsErrorModal(location);
      return;
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text('Mencari rute ke ${location.placeName}...'),
              ),
            ],
          ),
          duration: const Duration(seconds: 2),
          backgroundColor: AppTheme.primary,
        ),
      );
    }

    try {
      final route = await _routingService.getRoute(
        origin: origin,
        destination: LatLng(location.latitude, location.longitude),
        placeName: location.placeName,
      );

      if (!mounted) return;

      setState(() {
        _currentRoute = route;
        _activeNavTarget = location;
        _currentStepIndex = 0;
        _distanceToActiveStepMeters =
            route.steps.isNotEmpty ? route.steps[0].distanceMeters : 0;
        _remainingDistanceToDestMeters = route.totalDistanceMeters;
        if (autoStartLive) {
          _isLiveNavigating = true;
          _isRoutePreview = false;
        } else {
          _isRoutePreview = true;
          _isLiveNavigating = false;
        }
      });

      // Fit bounds rute agar seluruh jalur terlihat
      if (route.points.isNotEmpty) {
        final firstPoint = route.points.first;
        final isSinglePoint = route.points.every(
          (point) =>
              point.latitude == firstPoint.latitude &&
              point.longitude == firstPoint.longitude,
        );

        if (isSinglePoint) {
          _mapController.move(firstPoint, 17.0);
        } else {
          final bounds = LatLngBounds.fromPoints(route.points);
          _mapController.fitCamera(
            CameraFit.bounds(
              bounds: bounds,
              padding: const EdgeInsets.symmetric(horizontal: 50, vertical: 70),
            ),
          );
        }
      }

      if (autoStartLive) {
        _startLiveNavigation();
      }
    } catch (e) {
      if (!mounted) return;
      _showLocationError('Gagal memuat rute navigasi: $e');
    }
  }

  void _startLiveNavigation() {
    if (_currentRoute == null || _activeNavTarget == null) return;

    setState(() {
      _isLiveNavigating = true;
      _isRoutePreview = false;
      _followCamera = true;
      _currentStepIndex = 0;
      _lastSpokenInstruction = '';
    });

    _voiceService.init();
    _voiceService.speak(
      'Navigasi menuju ${_activeNavTarget!.placeName} dimulai. Ikuti rute pada peta.',
    );

    if (_deviceLocation != null) {
      _mapController.move(_deviceLocation!, 17.5);
      _updateNavProgress(_deviceLocation!);
    }

    _startTrackingPosition();
  }

  void _startTrackingPosition() {
    _positionStreamSub?.cancel();
    _positionStreamSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 3,
      ),
    ).listen((position) {
      if (!mounted || !_isLiveNavigating) return;

      final userLoc = LatLng(position.latitude, position.longitude);
      setState(() {
        _deviceLocation = userLoc;
      });

      if (_followCamera) {
        _mapController.move(userLoc, 17.5);
      }

      _updateNavProgress(userLoc);
    });
  }

  void _updateNavProgress(LatLng userLoc) {
    if (_activeNavTarget == null || _currentRoute == null) return;

    final distToDestMeters = Geolocator.distanceBetween(
      userLoc.latitude,
      userLoc.longitude,
      _activeNavTarget!.latitude,
      _activeNavTarget!.longitude,
    );

    setState(() {
      _remainingDistanceToDestMeters = distToDestMeters;
    });

    // Cek kedatangan (radius <= 35 meter)
    if (distToDestMeters <= 35) {
      _positionStreamSub?.cancel();
      _voiceService.speak(
        'Selamat, Anda telah tiba di tujuan: ${_activeNavTarget!.placeName}',
      );
      _showArrivalDialog(_activeNavTarget!.placeName);
      _stopNavigation();
      return;
    }

    // Kemajuan langkah turn-by-turn
    final steps = _currentRoute!.steps;
    if (steps.isNotEmpty && _currentStepIndex < steps.length) {
      final currentStep = steps[_currentStepIndex];
      final distToStep = Geolocator.distanceBetween(
        userLoc.latitude,
        userLoc.longitude,
        currentStep.location.latitude,
        currentStep.location.longitude,
      );

      setState(() {
        _distanceToActiveStepMeters = distToStep;
      });

      // Jika dalam jarak 25 meter dari titik manuver dan bukan langkah terakhir
      if (distToStep < 25 && _currentStepIndex < steps.length - 1) {
        setState(() {
          _currentStepIndex++;
          final nextStep = steps[_currentStepIndex];
          _distanceToActiveStepMeters = Geolocator.distanceBetween(
            userLoc.latitude,
            userLoc.longitude,
            nextStep.location.latitude,
            nextStep.location.longitude,
          );
        });
      }

      // Suarakan instruksi jika baru
      final activeStep = steps[_currentStepIndex];
      final voiceText =
          'Dalam ${_distanceToActiveStepMeters.round()} meter, ${activeStep.instruction}';
      if (_voiceEnabled &&
          voiceText != _lastSpokenInstruction &&
          _distanceToActiveStepMeters > 30) {
        _lastSpokenInstruction = voiceText;
        _voiceService.speak(voiceText);
      }
    }
  }

  void _stopNavigation() {
    _positionStreamSub?.cancel();
    _voiceService.stop();
    setState(() {
      _isLiveNavigating = false;
      _followCamera = true;
      _currentStepIndex = 0;
    });
  }

  void _clearRoute() {
    _stopNavigation();
    setState(() {
      _isRoutePreview = false;
      _currentRoute = null;
      _activeNavTarget = null;
    });
  }

  void _showArrivalDialog(String placeName) {
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (context) => SystemResponseDialog.success(
        title: 'Tiba di Tujuan!',
        description: 'Selamat, Anda telah sampai di $placeName.',
        buttonText: 'Selesai',
        imagePath: 'public/laporan sukses.svg',
        onButtonPressed: () => Navigator.pop(context),
      ),
    );
  }

  void _showGpsErrorModal(MapLocation destination) {
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (context) => SystemResponseDialog.error(
        title: 'Lokasi Belum Aktif',
        description:
            'Sleman Akses membutuhkan akses GPS untuk memandu rute langsung. Silakan aktifkan GPS perangkat Anda.',
        buttonText: 'Coba Deteksi Lagi',
        imagePath: 'public/maskot-side-eye.svg',
        onButtonPressed: () async {
          Navigator.pop(context);
          await _requestAndFetchLocation();
          if (_deviceLocation != null) {
            startNavigationTo(destination);
          }
        },
      ),
    );
  }

  void _showLocationDetails(BuildContext context, MapLocation location) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        final textTheme = Theme.of(context).textTheme;
        final colorScheme = Theme.of(context).colorScheme;
        return SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              8,
              20,
              24 + MediaQuery.of(context).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StatefulBuilder(
                  builder: (context, setSheetState) {
                    final photoUrls = location.photoUrl.isNotEmpty
                        ? location.photoUrl.split(',')
                        : [];
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Stack(
                        children: [
                          AspectRatio(
                            aspectRatio: 16 / 9,
                            child: photoUrls.isNotEmpty
                                ? PageView.builder(
                                    itemCount: photoUrls.length,
                                    onPageChanged: (index) {
                                      setSheetState(() {
                                        // This will only work if we keep track of index, but since we define the variable inside _showLocationDetails (we can't easily without editing above), we can just use a PageController or skip dynamic text and just use an indicator if needed, but actually we can define the variable outside StatefulBuilder.
                                        // Wait, I will just do a simple PageView without text indicator to keep it extremely simple and avoid rewriting the signature. People can naturally swipe. Or better, let me use a dot indicator by just mapping over it?
                                        // Let me just declare a local variable `int currentPhotoIndex = 0;` inside the builder? No, it resets on setState.
                                        // I'll just use PageView, it's enough.
                                      });
                                    },
                                    itemBuilder: (context, index) {
                                      return CachedNetworkImage(
                                        imageUrl: photoUrls[index].trim(),
                                        fit: BoxFit.cover,
                                        errorWidget: (_, __, ___) {
                                          return Container(
                                            color: Colors.black12,
                                            alignment: Alignment.center,
                                            child: const Icon(
                                              Icons.image_not_supported,
                                            ),
                                          );
                                        },
                                      );
                                    },
                                  )
                                : Container(
                                    color: Colors.black12,
                                    alignment: Alignment.center,
                                    child: const Icon(
                                      Icons.image_not_supported,
                                    ),
                                  ),
                          ),
                          Positioned(
                            top: 12,
                            left: 12,
                            child: location.facilityType.isNotEmpty
                                ? _buildBadge(
                                    label: location.facilityType.toUpperCase(),
                                    background: colorScheme.secondary,
                                    foreground: colorScheme.primary,
                                  )
                                : const SizedBox.shrink(),
                          ),
                          Positioned(
                            top: 12,
                            right: 12,
                            child: location.status.isNotEmpty
                                ? _buildBadge(
                                    label: _statusLabel(location.status),
                                    background: _statusColor(
                                      colorScheme,
                                      location.status,
                                    ),
                                    foreground: colorScheme.onPrimary,
                                  )
                                : const SizedBox.shrink(),
                          ),
                          if (photoUrls.length > 1)
                            Positioned(
                              bottom: 12,
                              left: 0,
                              right: 0,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withOpacity(0.5),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.swipe,
                                          color: Colors.white,
                                          size: 14,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Geser untuk melihat ${photoUrls.length} foto',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 16),
                if (location.placeName.isNotEmpty)
                  Text(
                    location.placeName,
                    style: textTheme.titleLarge?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                if (location.placeName.isNotEmpty) const SizedBox(height: 8),
                if (location.address.isNotEmpty)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.location_on, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          location.address,
                          style: textTheme.bodyMedium?.copyWith(
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                if (location.address.isNotEmpty) const SizedBox(height: 8),
                if (location.reportedBy.isNotEmpty)
                  Text(
                    'Dilaporkan oleh ${location.reportedBy}',
                    style: textTheme.bodySmall?.copyWith(
                      color: AppTheme.textMuted,
                    ),
                  ),
                if (location.placeName.isNotEmpty ||
                    location.address.isNotEmpty ||
                    location.reportedBy.isNotEmpty)
                  const SizedBox(height: 20),
                Text(
                  'Fitur Aksesibilitas',
                  style: textTheme.titleMedium?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                if (_controller.categories.value.isEmpty)
                  Text('Belum ada data fasilitas.', style: textTheme.bodyMedium)
                else
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: _controller.categories.value.map((category) {
                      final match = location.facilities.firstWhere(
                        (facility) =>
                            facility.category.toLowerCase().trim() ==
                            category.name.toLowerCase().trim(),
                        orElse: () => const MapFacility(
                          category: '',
                          iconMarker: '',
                          available: false,
                        ),
                      );
                      final isAvailable =
                          match.category.isNotEmpty && match.available == true;
                      final iconColor = isAvailable
                          ? colorScheme.primary
                          : AppTheme.border;
                      final textColor = isAvailable
                          ? AppTheme.textPrimary
                          : AppTheme.textMuted;
                      final iconData = _resolveFacilityIcon(category.name);

                      return Container(
                        width: (MediaQuery.of(context).size.width - 64) / 2,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: isAvailable
                              ? AppTheme.secondary
                              : AppTheme.surface,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: isAvailable
                                  ? AppTheme.primary
                                  : AppTheme.border,
                              offset: const Offset(4, 4),
                              blurRadius: 0,
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Icon(iconData, color: iconColor, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                category.name,
                                style: textTheme.bodyMedium?.copyWith(
                                  color: textColor,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                const SizedBox(height: 20),
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(26),
                    boxShadow: const [
                      BoxShadow(
                        color: AppTheme.primary,
                        offset: Offset(4, 4),
                        blurRadius: 0,
                      ),
                    ],
                  ),
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context); // Tutup bottom sheet
                      startNavigationTo(location);
                    },
                    icon: const Icon(Icons.navigation),
                    label: const Text('Rute Navigasi'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.secondary,
                      foregroundColor: AppTheme.primary,
                      elevation: 0,
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(26),
                      ),
                    ),
                  ),
                ),
                if (_selectedIndex != 0) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(26),
                      boxShadow: const [
                        BoxShadow(
                          color: AppTheme.secondary,
                          offset: Offset(4, 4),
                          blurRadius: 0,
                        ),
                      ],
                    ),
                    child: ElevatedButton.icon(
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (context) => SystemResponseDialog.success(
                            title: 'Menuju Lokasi',
                            description:
                                'Mari lanjutkan, Kami akan menampilkan lokasi nya!',
                            buttonText: 'Lanjutkan',
                            onButtonPressed: () {
                              Navigator.pop(context); // Tutup dialog
                              Navigator.pop(context); // Tutup bottom sheet
                              openLocationOnMap(
                                location.latitude,
                                location.longitude,
                              );
                            },
                          ),
                        );
                      },
                      icon: const Icon(Icons.map),
                      label: const Text('Lihat di Peta'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: AppTheme.surface,
                        elevation: 0,
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(26),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.center,
                  child: TextButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              FacilityDetailScreen(location: location),
                        ),
                      );
                    },
                    child: Text(
                      'Lihat Detail Lengkap',
                      style: textTheme.bodyMedium?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBadge({
    required String label,
    required Color background,
    required Color foreground,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontWeight: FontWeight.w700,
          fontSize: 12,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  String _statusLabel(String status) {
    final normalized = status.toLowerCase().trim();
    if (normalized == 'active') {
      return 'AKTIF';
    }
    if (normalized == 'inactive') {
      return 'NONAKTIF';
    }
    if (normalized.isEmpty) {
      return 'STATUS';
    }
    return normalized.toUpperCase();
  }

  Color _statusColor(ColorScheme scheme, String status) {
    final normalized = status.toLowerCase().trim();
    if (normalized == 'inactive') {
      return AppTheme.error;
    }
    return scheme.primary;
  }

  LatLng _resolveInitialCenter(List<MapLocation> locations) {
    if (locations.isNotEmpty) {
      return LatLng(locations.first.latitude, locations.first.longitude);
    }
    return const LatLng(-7.801194, 110.364917);
  }
}
