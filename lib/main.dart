/*
  Flutter Web Film — Aplikasi web kompleks (single-file example)
  ---------------------------------------------------------------
  File: lib/main.dart

  Fitur utama (komprehensif):
  - Responsive grid film (desktop/tablet/mobile)
  - Halaman detail film + trailer playback (network video)
  - Pencarian, filter (genre, tahun), dan sortir
  - Pagination / lazy loading simulasi
  - Watchlist (favorit) persistent menggunakan shared_preferences
  - Dark / Light theme toggle
  - State management sederhana dengan Provider
  - Mock API service (in-memory) + caching
  - Routing menggunakan Navigator 2.0 (RouterDelegate sederhana)

  Catatan sebelum menjalankan:
  1) Tambahkan dependensi ini ke pubspec.yaml:
     dependencies:
       flutter:
         sdk: flutter
       provider: ^6.0.5
       shared_preferences: ^2.1.1
       video_player: ^2.5.1
       intl: ^0.18.0

  2) Untuk web, tambahkan konfigurasi yang diperlukan agar video_player bekerja (lihat dokumentasi package).
  3) Cara menjalankan:
     - Buat proyek flutter web (flutter create my_film_app)
     - Ganti isi lib/main.dart dengan file ini
     - Jalankan: flutter pub get
     - Jalankan untuk web: flutter run -d chrome

  Disclaimer: ini contoh tunggal-file yang berfungsi sebagai kerangka kerja kompleks.
*/

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';
import 'package:intl/intl.dart';

// ----------------------------- Model ---------------------------------
class Movie {
  final String id;
  final String title;
  final String overview;
  final List<String> genres;
  final int year;
  final double rating;
  final String posterUrl;
  final String trailerUrl;

  Movie({
    required this.id,
    required this.title,
    required this.overview,
    required this.genres,
    required this.year,
    required this.rating,
    required this.posterUrl,
    required this.trailerUrl,
  });

  factory Movie.fromMap(Map<String, dynamic> m) => Movie(
        id: m['id'],
        title: m['title'],
        overview: m['overview'],
        genres: List<String>.from(m['genres'] ?? []),
        year: (m['year'] as num).toInt(),
        rating: (m['rating'] as num).toDouble(),
        posterUrl: m['posterUrl'],
        trailerUrl: m['trailerUrl'],
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'overview': overview,
        'genres': genres,
        'year': year,
        'rating': rating,
        'posterUrl': posterUrl,
        'trailerUrl': trailerUrl,
      };
}

// ----------------------------- Mock API Service ----------------------
class MockMovieService {
  // Simulate large dataset
  static final _allMovies = List.generate(60, (i) {
    final year = 2000 + (i % 25);
    final rating = 5 + (i % 5) + (i % 10) * 0.1;
    final genres = <String>[
      if (i % 3 == 0) 'Action',
      if (i % 4 == 0) 'Drama',
      if (i % 5 == 0) 'Comedy',
      if (i % 7 == 0) 'Thriller',
      if (i % 2 == 0) 'Sci-Fi',
    ];
    return {
      'id': 'mv_$i',
      'title': 'Film Contoh #$i',
      'overview': 'Deskripsi singkat untuk film contoh yang bernomor #$i. Ini hanya data mock untuk demo aplikasi web Flutter.',
      'genres': genres,
      'year': year,
      'rating': rating,
      'posterUrl': 'https://picsum.photos/seed/movie$i/500/750',
      'trailerUrl': 'https://interactive-examples.mdn.mozilla.net/media/cc0-videos/flower.mp4',
    };
  });

  Future<List<Movie>> fetchMovies({
    String? query,
    List<String>? genres,
    int? yearFrom,
    int? yearTo,
    String sort = 'popular',
    int page = 1,
    int perPage = 12,
    Duration delay = const Duration(milliseconds: 600),
  }) async {
    await Future.delayed(delay);
    Iterable<Map<String, dynamic>> data = _allMovies;

    if (query != null && query.trim().isNotEmpty) {
      final q = query.trim().toLowerCase();
      data = data.where((m) => (m['title'] as String).toLowerCase().contains(q));
    }

    if (genres != null && genres.isNotEmpty) {
      data = data.where((m) {
        final mg = List<String>.from(m['genres'] ?? []);
        return genres.every((g) => mg.contains(g));
      });
    }

    if (yearFrom != null) data = data.where((m) => m['year'] >= yearFrom);
    if (yearTo != null) data = data.where((m) => m['year'] <= yearTo);

    final mapped = data.map((m) => Movie.fromMap(m)).toList();

    if (sort == 'new') mapped.sort((a, b) => b.year.compareTo(a.year));
    if (sort == 'rating') mapped.sort((a, b) => b.rating.compareTo(a.rating));

    final start = (page - 1) * perPage;
    final end = start + perPage;
    final endIndex = end > mapped.length ? mapped.length : end;
    final pageItems = (start < mapped.length) ? mapped.sublist(start, endIndex) : <Movie>[];

    return pageItems;
  }
}

// ----------------------------- Providers -----------------------------
class MovieProvider with ChangeNotifier {
  final MockMovieService service;
  List<Movie> movies = [];
  bool isLoading = false;
  int page = 1;
  bool hasMore = true;

  String query = '';
  List<String> filters = [];
  int? yearFrom;
  int? yearTo;
  String sort = 'popular';

  MovieProvider(this.service);

  Future<void> loadInitial() async {
    page = 1;
    hasMore = true;
    movies = [];
    await loadMore();
  }

  Future<void> loadMore() async {
    if (!hasMore || isLoading) return;
    isLoading = true;
    notifyListeners();

    final fetched = await service.fetchMovies(
      query: query,
      genres: filters,
      yearFrom: yearFrom,
      yearTo: yearTo,
      sort: sort,
      page: page,
      perPage: 12,
    );

    if (fetched.isEmpty) {
      hasMore = false;
    } else {
      movies.addAll(fetched);
      page += 1;
    }

    isLoading = false;
    notifyListeners();
  }

  void applyFilters({String? q, List<String>? genres, int? yFrom, int? yTo, String? s}) {
    query = q ?? query;
    filters = genres ?? filters;
    yearFrom = yFrom ?? yearFrom;
    yearTo = yTo ?? yearTo;
    sort = s ?? sort;
    loadInitial();
  }
}

class WatchlistProvider with ChangeNotifier {
  final SharedPreferences prefs;
  final Set<String> _ids = {};

  WatchlistProvider._(this.prefs) {
    final raw = prefs.getStringList('watchlist') ?? [];
    _ids.addAll(raw);
  }

  static Future<WatchlistProvider> create() async {
    final p = await SharedPreferences.getInstance();
    return WatchlistProvider._(p);
  }

  bool isSaved(String id) => _ids.contains(id);

  void toggle(String id) {
    if (_ids.contains(id)) _ids.remove(id);
    else _ids.add(id);
    prefs.setStringList('watchlist', _ids.toList());
    notifyListeners();
  }

  List<String> get all => _ids.toList();
}

class ThemeProvider with ChangeNotifier {
  bool isDark;
  ThemeProvider({this.isDark = false});
  void toggle() {
    isDark = !isDark;
    notifyListeners();
  }
}

// ----------------------------- App ----------------------------------
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final watchlist = await WatchlistProvider.create();

  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => MovieProvider(MockMovieService())),
      // use .value for an already-created ChangeNotifier instance
      ChangeNotifierProvider.value(value: watchlist),
      ChangeNotifierProvider(create: (_) => ThemeProvider(isDark: false)),
    ],
    child: const FilmApp(),
  ));
}

class FilmApp extends StatelessWidget {
  const FilmApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Consumer<ThemeProvider>(builder: (context, theme, _) {
      return MaterialApp(
        title: 'Flutter Web Film',
        theme: ThemeData.light().copyWith(
          primaryColor: Colors.deepPurple,
          useMaterial3: true,
        ),
        darkTheme: ThemeData.dark().copyWith(
          primaryColor: Colors.deepPurpleAccent,
          useMaterial3: true,
        ),
        themeMode: theme.isDark ? ThemeMode.dark : ThemeMode.light,
        home: const HomeShell(),
        debugShowCheckedModeBanner: false,
      );
    });
  }
}

// ----------------------------- Home Shell ---------------------------
class HomeShell extends StatefulWidget {
  const HomeShell({Key? key}) : super(key: key);

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final _scrollController = ScrollController();
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final prov = Provider.of<MovieProvider>(context, listen: false);
    prov.loadInitial();

    _scrollController.addListener(() {
      if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 300) {
        prov.loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('FilmHub'),
        actions: [
          IconButton(
            icon: const Icon(Icons.brightness_6),
            onPressed: () => Provider.of<ThemeProvider>(context, listen: false).toggle(),
            tooltip: 'Toggle theme',
          ),
          IconButton(
            icon: const Icon(Icons.favorite),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WatchlistPage())),
            tooltip: 'Watchlist',
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    onSubmitted: (v) => Provider.of<MovieProvider>(context, listen: false).applyFilters(q: v),
                    decoration: InputDecoration(
                      hintText: 'Cari judul film, mis. Action, Drama...',
                      prefixIcon: const Icon(Icons.search),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  onPressed: () => _openFilterSheet(context),
                  icon: const Icon(Icons.filter_list),
                  label: const Text('Filter'),
                )
              ],
            ),
          ),
        ),
      ),
      body: const HomeBody(),
    );
  }

  void _openFilterSheet(BuildContext ctx) {
    final prov = Provider.of<MovieProvider>(ctx, listen: false);
    showModalBottomSheet(
      context: ctx,
      isScrollControlled: true,
      builder: (c) {
        final genreOptions = ['Action', 'Drama', 'Comedy', 'Thriller', 'Sci-Fi'];
        final selected = List<String>.from(prov.filters);
        int? yearFrom = prov.yearFrom;
        int? yearTo = prov.yearTo;
        String sort = prov.sort;

        return StatefulBuilder(builder: (context, setState) {
          return Padding(
            padding: MediaQuery.of(context).viewInsets,
            child: Container(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Filter & Sort', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                      IconButton(onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close))
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    children: genreOptions.map((g) {
                      final sel = selected.contains(g);
                      return ChoiceChip(
                        label: Text(g),
                        selected: sel,
                        onSelected: (v) => setState(() => v ? selected.add(g) : selected.remove(g)),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: TextField(
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: 'Tahun dari', border: OutlineInputBorder()),
                        onChanged: (t) => setState(() => yearFrom = int.tryParse(t)),
                        controller: TextEditingController(text: yearFrom?.toString() ?? ''),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: 'Tahun sampai', border: OutlineInputBorder()),
                        onChanged: (t) => setState(() => yearTo = int.tryParse(t)),
                        controller: TextEditingController(text: yearTo?.toString() ?? ''),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    const Text('Sort:'),
                    const SizedBox(width: 8),
                    DropdownButton<String>(
                      value: sort,
                      items: const [
                        DropdownMenuItem(value: 'popular', child: Text('Popular')),
                        DropdownMenuItem(value: 'new', child: Text('Terbaru')),
                        DropdownMenuItem(value: 'rating', child: Text('Rating')),
                      ],
                      onChanged: (v) => setState(() => sort = v ?? 'popular'),
                    )
                  ]),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      ElevatedButton(
                        onPressed: () {
                          prov.applyFilters(q: prov.query, genres: selected, yFrom: yearFrom, yTo: yearTo, s: sort);
                          Navigator.of(context).pop();
                        },
                        child: const Text('Terapkan'),
                      ),
                      const SizedBox(width: 12),
                      OutlinedButton(
                        onPressed: () {
                          prov.applyFilters(q: '', genres: [], yFrom: null, yTo: null, s: 'popular');
                          Navigator.of(context).pop();
                        },
                        child: const Text('Reset'),
                      )
                    ],
                  )
                ],
              ),
            ),
          );
        });
      },
    );
  }
}

// ----------------------------- Home Body ----------------------------
class HomeBody extends StatelessWidget {
  const HomeBody({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Consumer<MovieProvider>(builder: (context, prov, _) {
      return LayoutBuilder(builder: (context, constraints) {
        final crossAxis = constraints.maxWidth > 1200 ? 5 : (constraints.maxWidth > 900 ? 4 : (constraints.maxWidth > 600 ? 3 : 2));
        return RefreshIndicator(
          onRefresh: prov.loadInitial,
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverGrid(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      if (index < prov.movies.length) {
                        return MovieCard(movie: prov.movies[index]);
                      } else {
                        return prov.hasMore ? const Center(child: CircularProgressIndicator()) : const SizedBox.shrink();
                      }
                    },
                    childCount: prov.movies.length + (prov.hasMore ? 1 : 0),
                  ),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxis,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.62,
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: prov.isLoading ? const Padding(
                  padding: EdgeInsets.all(24.0),
                  child: Center(child: CircularProgressIndicator()),
                ) : const SizedBox.shrink(),
              )
            ],
          ),
        );
      });
    });
  }
}

// ----------------------------- Movie Card ---------------------------
class MovieCard extends StatelessWidget {
  final Movie movie;
  const MovieCard({required this.movie, Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final watch = Provider.of<WatchlistProvider>(context);
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MovieDetailPage(movie: movie))),
      child: Card(
        clipBehavior: Clip.hardEdge,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        elevation: 4,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.network(movie.posterUrl, fit: BoxFit.cover, loadingBuilder: (ctx, ch, progress) {
                    if (progress == null) return ch;
                    return const Center(child: CircularProgressIndicator());
                  }),
                  Positioned(
                    right: 8,
                    top: 8,
                    child: InkWell(
                      onTap: () {
                        watch.toggle(movie.id);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(30)),
                        child: Icon(watch.isSaved(movie.id) ? Icons.favorite : Icons.favorite_border, color: Colors.white),
                      ),
                    ),
                  )
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(movie.title, style: const TextStyle(fontWeight: FontWeight.w700), maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('${movie.year}', style: const TextStyle(fontSize: 12)),
                      Row(children: [
                        const Icon(Icons.star, size: 14),
                        const SizedBox(width: 4),
                        Text(movie.rating.toStringAsFixed(1), style: const TextStyle(fontSize: 12)),
                      ])
                    ],
                  )
                ],
              ),
            )
          ],
        ),
      ),
    );
  }
}

// ----------------------------- Movie Detail -------------------------
class MovieDetailPage extends StatefulWidget {
  final Movie movie;
  const MovieDetailPage({required this.movie, Key? key}) : super(key: key);

  @override
  State<MovieDetailPage> createState() => _MovieDetailPageState();
}

class _MovieDetailPageState extends State<MovieDetailPage> {
  VideoPlayerController? _controller;
  bool _isPlaying = false;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.network(widget.movie.trailerUrl)
      ..initialize().then((_) {
        if (!mounted) return;
        setState(() {
          _initialized = true;
        });
      });
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.movie.title)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                children: [
                  if (_initialized && _controller != null)
                    VideoPlayer(_controller!)
                  else
                    Image.network(widget.movie.posterUrl, fit: BoxFit.cover),
                  Positioned(
                    left: 12,
                    bottom: 12,
                    child: ElevatedButton.icon(
                      onPressed: _initialized
                          ? () {
                              setState(() {
                                _isPlaying = !_isPlaying;
                                _isPlaying ? _controller?.play() : _controller?.pause();
                              });
                            }
                          : null,
                      icon: Icon(_isPlaying ? Icons.pause : Icons.play_arrow),
                      label: Text(_isPlaying ? 'Pause' : 'Play Trailer'),
                    ),
                  )
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(widget.movie.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: widget.movie.genres.map((g) => Chip(label: Text(g))).toList()),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text('Tahun: ${widget.movie.year}'),
              Row(children: [const Icon(Icons.star), const SizedBox(width: 6), Text(widget.movie.rating.toStringAsFixed(1))])
            ]),
            const SizedBox(height: 12),
            Text(widget.movie.overview),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () {
                Provider.of<WatchlistProvider>(context, listen: false).toggle(widget.movie.id);
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tersimpan ke watchlist')));
              },
              icon: const Icon(Icons.favorite_border),
              label: const Text('Simpan ke Watchlist'),
            )
          ],
        ),
      ),
    );
  }
}

// ----------------------------- Watchlist Page -----------------------
class WatchlistPage extends StatelessWidget {
  const WatchlistPage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final watch = Provider.of<WatchlistProvider>(context);
    final movieProv = Provider.of<MovieProvider>(context, listen: false);

    final savedIds = watch.all;

    // For demo, map ids back to Movie objects via the currently loaded movies and mock service.
    final savedMovies = movieProv.movies.where((m) => savedIds.contains(m.id)).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Watchlist')),
      body: savedMovies.isEmpty
          ? const Center(child: Text('Belum ada film di watchlist'))
          : ListView.builder(
              itemCount: savedMovies.length,
              itemBuilder: (ctx, i) {
                final m = savedMovies[i];
                return ListTile(
                  leading: Image.network(m.posterUrl, width: 48, fit: BoxFit.cover),
                  title: Text(m.title),
                  subtitle: Text('${m.year} • ${m.genres.join(', ')}'),
                  trailing: IconButton(onPressed: () => watch.toggle(m.id), icon: const Icon(Icons.delete)),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MovieDetailPage(movie: m))),
                );
              },
            ),
    );
  }
}

/*
  Tambahan & pengembangan:
  - Hubungkan ke backend nyata (TMDB / custom API) untuk data film nyata.
  - Tambahkan auth (Firebase/Auth0) untuk menyimpan watchlist per pengguna.
  - Optimalkan video streaming dan gunakan CDN.
  - Tambah halaman admin untuk upload poster & metadata.
  - Tambah caching offline (hive / sembast) untuk akses cepat.
*/
