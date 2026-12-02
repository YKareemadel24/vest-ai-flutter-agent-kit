import 'package:ai_wardrobe_app/features/weather/wardrobe_weather.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test(
    'weather uses exact city-local dates and omits missing temperatures',
    () async {
      final client = MockClient((request) async {
        if (request.url.path == '/v1/search') {
          expect(request.url.queryParameters['name'], 'Cairo');
          return http.Response(
            '{"results":[{"name":"Cairo","admin1":"Cairo",'
            '"country":"Egypt","latitude":30.04,"longitude":31.24}]}',
            200,
          );
        }
        expect(request.url.queryParameters['timezone'], 'auto');
        return http.Response(
          '{"daily":{"time":["2026-11-24","2026-11-25"],'
          '"temperature_2m_min":[12,null],"temperature_2m_max":[23,24],'
          '"precipitation_probability_max":[15,null]}}',
          200,
        );
      });
      addTearDown(client.close);
      final weather = OpenMeteoWeather(client);
      final cities = await weather.search('Cairo');
      expect(cities.single.label, 'Cairo, Egypt');
      final forecast = await weather.forecast(cities.single);
      expect(forecast['2026-11-24']?.high, 23);
      expect(forecast['2026-11-25'], isNull);
      expect(forecast['2026-12-24'], isNull);
    },
  );
}
