import { joinPaths, escapeFileUrl, removeParams } from '~/lib/utils/url_utility';

/**
 * Extracts the first path segment from a repository route path.
 * Typically used to extract the ref (branch/tag name) from a route.
 *
 * @param {string} path - The route path (e.g., '/master', '/develop/app/models', '/feature%2Fbranch')
 * @returns {string|null} The first path segment, or null if path is empty
 *
 * @example
 * extractFirstPathSegment('/master') => 'master'
 * extractFirstPathSegment('/develop/app/models') => 'develop'
 * extractFirstPathSegment('/feature%2Fbranch') => 'feature%2Fbranch' (encoded)
 * extractFirstPathSegment('/') => null
 */
export function extractFirstPathSegment(path) {
  const pathWithoutLeadingSlash = path.replace(/^\/+/, '');
  const firstSegment = pathWithoutLeadingSlash.split('/')[0];

  if (!firstSegment) {
    return null;
  }

  return firstSegment;
}

/**
 * Encodes a ref for Rails tree/blob and full-page commits URLs with encodeURI plus `#` escaping.
 * Literal `/` is required by Rails glob routes; the commits SPA instead uses
 * encodeURIComponent so its `/:ref/:path*` wildcard captures one path segment.
 *
 * @param {string} path - The ref to encode
 * @returns {string} The encoded ref, with slashes preserved
 */
export function encodeRepositoryPath(path) {
  if (!path) return '';

  // Start with encodeURI to handle most characters while preserving /
  let encoded = encodeURI(path);

  // Additional characters that need encoding for GitLab repository paths
  // but are not encoded by encodeURI()
  encoded = encoded.replace(/#/g, '%23');

  return encoded;
}

export function generateHistoryUrl(historyLink, path, refType) {
  const url = new URL(window.location.href);

  // Normalize '/' to empty string for repository root to avoid trailing slash
  const normalizedPath = path === '/' ? '' : path;

  url.pathname = joinPaths(
    removeParams(['ref_type'], historyLink),
    normalizedPath ? escapeFileUrl(normalizedPath) : '',
  );

  if (refType && !url.searchParams.get('ref_type')) {
    url.searchParams.set('ref_type', refType);
  }

  return url;
}
