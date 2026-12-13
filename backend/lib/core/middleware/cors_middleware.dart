import 'package:shelf/shelf.dart';

/// CORS middleware enforcing environment-configured allowed origins.
Middleware corsMiddleware({required List<String> allowedOrigins}) {
  return (Handler innerHandler) {
    return (Request request) async {
      final origin = request.headers['origin'];
      final isAllowed =
          origin != null &&
          (allowedOrigins.contains('*') || allowedOrigins.contains(origin));

      final corsHeaders = <String, String>{
        if (isAllowed) 'access-control-allow-origin': origin,
        'vary': 'Origin',
        'access-control-allow-methods': 'GET, POST, PUT, DELETE, OPTIONS',
        'access-control-allow-headers': 'Origin, Content-Type, Authorization',
        'access-control-max-age': '86400',
      };

      if (request.method.toUpperCase() == 'OPTIONS') {
        return Response(204, headers: corsHeaders);
      }

      final response = await innerHandler(request);
      return response.change(headers: corsHeaders);
    };
  };
}
