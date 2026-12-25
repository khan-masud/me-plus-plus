import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class LinkMetadata {
  final String url;
  final String title;
  final String? description;
  final String? imageUrl;
  final String faviconUrl;
  final String domain;
  final String? siteName;

  const LinkMetadata({
    required this.url,
    required this.title,
    this.description,
    this.imageUrl,
    required this.faviconUrl,
    required this.domain,
    this.siteName,
  });
}

class LinkMetadataService {
  /// Adds https:// to a bare address. "localhost:8080" and "example.com:443"
  /// look like a scheme but are not, so only known ones are kept.
  static String normalizeUrl(String urlString) {
    final trimmed = urlString.trim();
    final hasScheme = RegExp(r'^(https?|mailto|tel|sms):', caseSensitive: false).hasMatch(trimmed) ||
        trimmed.contains('://');
    return hasScheme ? trimmed : 'https://$trimmed';
  }

  static bool isWebUrl(String url) => RegExp('^https?://', caseSensitive: false).hasMatch(url);

  static String getFaviconUrl(String urlString) {
    try {
      final normalized = normalizeUrl(urlString);
      if (!isWebUrl(normalized)) return '';
      final uri = Uri.parse(normalized);
      final host = uri.host.isNotEmpty ? uri.host : 'default';
      return 'https://www.google.com/s2/favicons?domain=$host&sz=64';
    } catch (_) {
      return '';
    }
  }

  static Future<LinkMetadata> fetchMetadata(String urlString) async {
    final normalized = normalizeUrl(urlString);
    final uri = Uri.tryParse(normalized);
    final domain = uri?.host ?? '';
    final faviconUrl = getFaviconUrl(normalized);

    if (!isWebUrl(normalized)) {
      return LinkMetadata(url: normalized, title: normalized.split(':').last, faviconUrl: '', domain: '');
    }

    String title = '';
    String? description;
    String? imageUrl;
    String? siteName;

    try {
      final response = await http.get(
        Uri.parse(normalized),
        headers: {
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36',
          'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
        },
      ).timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        // Most pages are UTF-8, but the header often does not say so.
        final html = utf8.decode(response.bodyBytes, allowMalformed: true);

        // 1. Title
        title = extractMetaTag(html, 'og:title') ??
            extractMetaTag(html, 'twitter:title') ??
            _extractTag(html, 'title') ??
            '';

        // 2. Description
        description = extractMetaTag(html, 'og:description') ??
            extractMetaTag(html, 'description') ??
            extractMetaTag(html, 'twitter:description');

        // 3. Image
        var rawImage = extractMetaTag(html, 'og:image') ??
            extractMetaTag(html, 'og:image:secure_url') ??
            extractMetaTag(html, 'twitter:image') ??
            extractMetaTag(html, 'twitter:image:src');

        if (rawImage != null && rawImage.isNotEmpty) {
          if (rawImage.startsWith('//')) {
            rawImage = 'https:$rawImage';
          } else if (rawImage.startsWith('/') && uri != null) {
            rawImage = '${uri.scheme}://${uri.host}$rawImage';
          }
          imageUrl = rawImage;
        }

        // 4. Site Name
        siteName = extractMetaTag(html, 'og:site_name');
      }
    } catch (e) {
      debugPrint('LinkMetadataService fetch error for $normalized: $e');
    }

    if (title.isEmpty) {
      title = domain.isNotEmpty ? domain : normalized;
    }

    return LinkMetadata(
      url: normalized,
      title: _decodeHtmlEntities(title),
      description: description != null ? _decodeHtmlEntities(description) : null,
      imageUrl: imageUrl,
      faviconUrl: faviconUrl,
      domain: domain,
      siteName: siteName,
    );
  }

  @visibleForTesting
  static String? extractMetaTag(String html, String nameOrProperty) {
    // Attributes may come in either order and in either kind of quotes.
    final name = '(?:property|name)=["\']$nameOrProperty["\']';
    const content = 'content=(["\'])(.*?)\\1';
    for (final pattern in ['<meta[^>]*$name[^>]*$content', '<meta[^>]*$content[^>]*$name']) {
      final value = RegExp(pattern, caseSensitive: false, dotAll: true).firstMatch(html)?.group(2)?.trim();
      if (value != null && value.isNotEmpty) return value;
    }
    return null;
  }

  static String? _extractTag(String html, String tagName) {
    final regExp = RegExp('<$tagName[^>]*>(.*?)</$tagName>', caseSensitive: false, dotAll: true);
    final match = regExp.firstMatch(html);
    if (match != null && match.group(1) != null) {
      return match.group(1)!.trim();
    }
    return null;
  }

  static String _decodeHtmlEntities(String text) {
    return text
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&nbsp;', ' ')
        .trim();
  }
}
