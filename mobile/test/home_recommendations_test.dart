import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:freind_resturent/api.dart';
import 'package:freind_resturent/home_recommendations.dart';

class _OrderApi extends RestaurantApi {
  bool offline = false;

  @override
  Future<List<Json>> receipts() async => [
    {'id': 'done', 'token': 'saved-done-token'},
    {'id': 'cancelled', 'token': 'saved-cancelled-token'},
  ];

  @override
  Future<dynamic> call(
    String path, {
    String method = 'GET',
    Json? data,
    Map<String, String> headers = const {},
  }) async {
    final name = path.split('/').last;
    expect(headers['X-Order-Token'], 'saved-$name-token');
    if (offline) throw Exception('No connection');
    return {
      'status': name == 'done' ? 'completed' : 'cancelled',
      'createdAt': '2026-12-16T00:00:00Z',
      'customer': {'address': 'Private address'},
      'lines': [
        {'productId': name == 'done' ? 1 : 2},
      ],
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'only completed order dish IDs and date are saved for offline ranking',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final api = _OrderApi();
      addTearDown(() => api.client.close(force: true));
      final recommendations = HomeRecommendations(api);
      final expected = [
        {
          'date': '2026-12-16T00:00:00Z',
          'ids': [1],
        },
      ];
      expect(await recommendations.refreshOrders(), expected);
      api.offline = true;
      expect(await recommendations.cachedOrders(), expected);
      expect(await recommendations.refreshOrders(), expected);
    },
  );

  test(
    'recent completed dishes and favourites rank available related dishes',
    () {
      Json dish(
        int id,
        String name,
        String category, {
        bool available = true,
      }) => {
        'id': id,
        'name': name,
        'category': category,
        'available': available,
        'price': 500,
        'variants': [
          {'name': 'Regular', 'price': 500},
        ],
      };
      final menu = [
        dish(1, 'House pizza', 'Pizza'),
        dish(2, 'Zinger burger', 'Burger'),
        dish(3, 'Spicy burger', 'Burger'),
        dish(4, 'Double burger', 'Burger', available: false),
        dish(5, 'Brownie', 'Dessert'),
      ];
      final now = DateTime.utc(2026, 12, 18);
      expect(
        HomeRecommendations.rank(menu, favourites: {}, completed: [], now: now),
        isEmpty,
      );
      final ranked = HomeRecommendations.rank(
        menu,
        favourites: {'1'},
        completed: [
          {
            'date': '2026-12-16T00:00:00Z',
            'ids': [2, 2, 4],
          },
          {
            'date': '2026-05-01T00:00:00Z',
            'ids': [5],
          },
        ],
        now: now,
      );
      expect(ranked.map((dish) => dish['id']), [2, 1, 3]);
    },
  );
}
