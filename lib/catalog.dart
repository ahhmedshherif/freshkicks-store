import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

final store = Uri.https('freshkicks-eg.com');
final cart = store.resolve('/shop-cart/');
final privacy = store.resolve('/freshkicks-store-app-privacy-policy/');
final terms = store.resolve('/terms-conditions/');

bool isStore(Uri url) =>
    url.scheme == 'https' &&
    (url.host == store.host || url.host == 'www.${store.host}') &&
    url.port == 443 &&
    url.userInfo.isEmpty;

bool isAccount(Uri url) {
  final segments = url.pathSegments.map((value) => value.toLowerCase());
  return segments.any(
        {'my-account', 'wp-login.php', 'wp-signup.php'}.contains,
      ) ||
      {'login', 'register', 'signup'}.contains(url.queryParameters['mode']);
}

class Product {
  const Product(this.name, this.url, this.image, this.price);

  factory Product.fromJson(Map<String, dynamic> json) => Product(
    json['name'] as String,
    Uri.parse(json['url'] as String),
    json['image'] as String,
    json['price'] as String,
  );

  final String name;
  final Uri url;
  final String image;
  final String price;

  Map<String, String> toJson() => {
    'name': name,
    'url': url.toString(),
    'image': image,
    'price': price,
  };
}

Future<List<Product>> fetchProducts(String search, int page) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
  try {
    final uri = store.replace(
      path: '/wp-json/wc/store/v1/products',
      queryParameters: {
        'search': search,
        'per_page': '20',
        'page': '$page',
        'stock_status[]': 'instock',
      },
    );
    final request = await client.getUrl(uri);
    request.followRedirects = false;
    final response = await request.close().timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw const HttpException('Catalog unavailable');
    }
    final data = await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 15));
    return (jsonDecode(data) as List<dynamic>)
        .map((entry) {
          final item = entry as Map<String, dynamic>;
          final prices = item['prices'] as Map<String, dynamic>;
          final images = item['images'] as List<dynamic>;
          final digits = prices['currency_minor_unit'] as int;
          final rawPrice = (prices['price'] as String).padLeft(digits + 1, '0');
          final cut = rawPrice.length - digits;
          final amount = digits == 0
              ? rawPrice
              : '${rawPrice.substring(0, cut)}.${rawPrice.substring(cut)}';
          final name = (item['name'] as String)
              .replaceAll('&amp;', '&')
              .replaceAll('&#8217;', '’')
              .replaceAll('&#8211;', '–')
              .replaceAll('&#215;', '×');
          final image = images.isEmpty
              ? ''
              : images.first['thumbnail'] as String;
          return Product(
            name,
            Uri.parse(item['permalink'] as String),
            image,
            '${prices['currency_code']} $amount',
          );
        })
        .where((item) => isStore(item.url))
        .toList();
  } finally {
    client.close(force: true);
  }
}

class Catalog extends StatefulWidget {
  const Catalog({
    required this.open,
    required this.saved,
    required this.toggle,
    this.showSaved = false,
    super.key,
  });
  final void Function(Uri) open;
  final Map<Uri, Product> saved;
  final void Function(Product) toggle;
  final bool showSaved;

  @override
  State<Catalog> createState() => _CatalogState();
}

class _CatalogState extends State<Catalog> {
  final search = TextEditingController();
  final products = <Product>[];
  int requestId = 0;
  int page = 0;
  String query = '';
  bool loading = false;
  bool failed = false;
  bool more = true;

  @override
  void initState() {
    super.initState();
    if (!widget.showSaved) load(reset: true);
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> load({bool reset = false}) async {
    final id = ++requestId;
    setState(() {
      if (reset) {
        query = search.text.trim();
        products.clear();
        page = 0;
        more = true;
      }
      loading = true;
      failed = false;
    });
    try {
      final result = await fetchProducts(query, page + 1);
      if (!mounted || id != requestId) return;
      setState(() {
        page++;
        products.addAll(result);
        more = result.length == 20;
        loading = false;
      });
    } catch (_) {
      if (!mounted || id != requestId) return;
      setState(() {
        failed = true;
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.showSaved ? widget.saved.values.toList() : products;
    return Column(
      children: [
        if (!widget.showSaved)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
            child: TextField(
              controller: search,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => load(reset: true),
              decoration: InputDecoration(
                hintText: 'Search the store',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                suffixIcon: IconButton(
                  tooltip: 'Search',
                  onPressed: () {
                    FocusScope.of(context).unfocus();
                    load(reset: true);
                  },
                  icon: const Icon(Icons.search),
                ),
              ),
            ),
          ),
        Expanded(
          child: items.isEmpty && !loading && !failed
              ? Center(
                  child: Text(
                    widget.showSaved
                        ? 'Save products to find them here.'
                        : 'No products found.',
                  ),
                )
              : ListView.builder(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 108),
                  itemCount: items.length + (widget.showSaved ? 0 : 1),
                  itemBuilder: (context, index) {
                    if (index == items.length) {
                      if (loading) return const LinearProgressIndicator();
                      if (failed) {
                        return TextButton(
                          onPressed: load,
                          child: const Text('Could not load products. Retry'),
                        );
                      }
                      return more
                          ? TextButton(
                              onPressed: load,
                              child: const Text('Load more'),
                            )
                          : const SizedBox.shrink();
                    }
                    final item = items[index];
                    final selected = widget.saved.containsKey(item.url);
                    return Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(10),
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Uri.tryParse(item.image)?.scheme == 'https'
                              ? Image.network(
                                  item.image,
                                  width: 62,
                                  height: 62,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => const Icon(
                                    Icons.image_not_supported_outlined,
                                  ),
                                )
                              : const Icon(Icons.image_outlined),
                        ),
                        title: Text(item.name),
                        subtitle: Text(item.price),
                        onTap: () => widget.open(item.url),
                        trailing: IconButton(
                          tooltip: selected
                              ? 'Remove from saved'
                              : 'Save product',
                          onPressed: () => widget.toggle(item),
                          icon: Icon(
                            selected ? Icons.favorite : Icons.favorite_border,
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
