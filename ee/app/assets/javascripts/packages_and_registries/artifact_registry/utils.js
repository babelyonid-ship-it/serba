import { joinPaths } from '@gitlab/frontend-utils';
import { numberToHumanSize } from '~/lib/utils/number_utils';
import { projectCommitPath } from '~/lib/utils/path_helpers/repository';
import { formatNumber, s__, sprintf } from '~/locale';
import {
  FILE_CHECKSUMS,
  FILES_EMPTY_DESCRIPTIONS,
  FILES_EMPTY_TITLES,
  MANIFEST_INDEX_MEDIA_TYPES,
  MANIFEST_KIND_COSIGN_ATTESTATION,
  MANIFEST_KIND_COSIGN_SBOM,
  MANIFEST_KIND_COSIGN_SIGNATURE,
  MANIFEST_KIND_IMAGE,
  MANIFEST_KIND_INDEX,
  MANIFEST_KIND_REFERRER,
  MANIFEST_KIND_SBOM,
  MANIFEST_KIND_SIGNATURE,
  MANIFEST_KIND_SLSA,
  MANIFEST_SBOM_ARTIFACT_TYPES,
  MANIFEST_SIGNATURE_ARTIFACT_TYPES,
  MANIFEST_SLSA_ARTIFACT_TYPES,
  MAVEN_FILE_CLASSIFIERS,
  NAMESPACE_STATE_ERROR_CODES,
  REGISTRY_DELETE_BLOCKED_STATUSES,
  REGISTRY_READ_ONLY_STATUSES,
  REPOSITORY_FORMAT_CONTAINER_FAMILY,
  REPOSITORY_FORMAT_DEBIAN,
  REPOSITORY_FORMATS_WITH_FILES,
  SETUP_TOOL_DNF4,
  REPOSITORY_FORMAT_GO,
  REPOSITORY_FORMAT_MAVEN,
  REPOSITORY_FORMAT_NPM,
  REPOSITORY_FORMAT_PATH_SEGMENTS,
  REPOSITORY_FORMAT_SIGNING_KEYS,
  REPOSITORY_FORMAT_RPM,
  REPOSITORY_KIND_HOSTED,
  RPM_VERSIONS_TABLE_FIELDS,
  DEBIAN_VERSIONS_TABLE_FIELDS,
  SHORT_DIGEST_LENGTH,
  VERSION_LIST_FAMILY_CONTAINERS,
  VERSION_LIST_FAMILY_PACKAGES,
  VERSIONS_TABLE_FIELDS,
} from './constants';
import { availableRepositoryFormats } from './formats';

export const isContainerFormat = (format) => REPOSITORY_FORMAT_CONTAINER_FAMILY.includes(format);

export const formatHasFiles = (format) => REPOSITORY_FORMATS_WITH_FILES.includes(format);

export const versionListFamily = (format) =>
  isContainerFormat(format) ? VERSION_LIST_FAMILY_CONTAINERS : VERSION_LIST_FAMILY_PACKAGES;

export const versionsTableFields = (format) => {
  if (format === REPOSITORY_FORMAT_DEBIAN) return DEBIAN_VERSIONS_TABLE_FIELDS;
  if (format === REPOSITORY_FORMAT_RPM) return RPM_VERSIONS_TABLE_FIELDS;

  return format === REPOSITORY_FORMAT_NPM
    ? VERSIONS_TABLE_FIELDS
    : VERSIONS_TABLE_FIELDS.filter(({ key }) => key !== 'tags');
};

export const versionLabel = ({ version, epoch }) =>
  epoch == null ? version : `${epoch}:${version}`;

// dnf's package specs take an architecture only after a release (`[epoch:]version-release.arch`)
export const rpmBuildLabel = ({ version, epoch, release, architecture }) => {
  const evr = versionLabel({ version, epoch });
  if (!release) return evr;

  return architecture ? `${evr}-${release}.${architecture}` : `${evr}-${release}`;
};

const debianBuildLabel = ({ version, suite, architecture }) =>
  suite && architecture
    ? sprintf(
        s__('ArtifactRegistry|%{version} (%{suite}, %{architecture})'),
        { version, suite, architecture },
        false,
      )
    : version;

// One Debian or RPM version can list several builds, so a build is named by what sets it apart.
export const buildLabel = (format, version) => {
  if (format === REPOSITORY_FORMAT_DEBIAN) return debianBuildLabel(version);
  if (format === REPOSITORY_FORMAT_RPM) return rpmBuildLabel(version);

  return version.version;
};

// Single quotes suppress every expansion; an embedded quote closes, escapes, reopens.
export const shellQuoted = (value) => `'${String(value).replaceAll("'", "'\\''")}'`;

// Artifact Registry gives every source package this architecture, and dnf installs no source package.
export const isRpmSourceBuild = ({ architecture } = {}) => architecture === 'src';

/* eslint-disable @gitlab/require-i18n-strings -- Shell commands are code, not interface copy. */
// dnf5 names the flag --srpm. dnf4 names it --source, and its download command comes from dnf-plugins-core.
// Both run as root: glab artifact-central login --dnf leaves the repository token readable by root only.
export const rpmSourceDownloadCommand = (tool, quotedSpec) =>
  tool === SETUP_TOOL_DNF4
    ? `sudo dnf install dnf-plugins-core && sudo dnf download --source ${quotedSpec}`
    : `sudo dnf download --srpm ${quotedSpec}`;
/* eslint-enable @gitlab/require-i18n-strings */

export const rpmPackageSpec = ({ name, ...build }) => `${name}-${rpmBuildLabel(build)}`;

// apt installs the host's architecture unless the package names one.
export const debianPackageSpec = ({ name, version, architecture }) =>
  `${architecture ? `${name}:${architecture}` : name}=${version}`;

export const artifactDisplayName = (artifact, format) => {
  if (!artifact) return '';

  if (format === REPOSITORY_FORMAT_MAVEN) return `${artifact.groupId}:${artifact.artifactId}`;
  if (format === REPOSITORY_FORMAT_GO) return artifact.path;

  return artifact.name;
};

export const artifactDeleteLabel = (format) =>
  isContainerFormat(format)
    ? s__('ArtifactRegistry|Delete image')
    : s__('ArtifactRegistry|Delete package');

export const artifactDeleteCopy = (artifact, format) => ({
  ...(isContainerFormat(format)
    ? {
        title: s__('ArtifactRegistry|Delete image?'),
        body: s__(
          'ArtifactRegistry|This action permanently deletes image %{name} and all of its manifests. This action cannot be undone.',
        ),
        phraseLabel: s__('ArtifactRegistry|Type the image name below to confirm: %{phrase}'),
      }
    : {
        title: s__('ArtifactRegistry|Delete package?'),
        body: s__(
          'ArtifactRegistry|This action permanently deletes package %{name} and all of its versions. This action cannot be undone.',
        ),
        phraseLabel: s__('ArtifactRegistry|Type the package name below to confirm: %{phrase}'),
      }),
  name: artifactDisplayName(artifact, format),
});

export const artifactDeletionScheduledMessage = (format) =>
  isContainerFormat(format)
    ? s__('ArtifactRegistry|Image successfully scheduled for deletion.')
    : s__('ArtifactRegistry|Package successfully scheduled for deletion.');

export const artifactRemovedMessage = (format) =>
  isContainerFormat(format)
    ? s__('ArtifactRegistry|Image was removed because it has no manifests left.')
    : s__('ArtifactRegistry|Package was removed because it has no versions left.');

export const artifactActionsToggleText = (artifact, format) =>
  sprintf(s__('ArtifactRegistry|More actions for %{name}'), {
    name: artifactDisplayName(artifact, format),
  });

// An unrecognized extension is returned raw rather than blank: AR stores no file type, so the
// name is the only source there is.
export const fileType = (fileName, format) => {
  const name = fileName ?? '';
  const separator = name.lastIndexOf('.');

  if (separator < 1) return '';

  if (format === REPOSITORY_FORMAT_MAVEN) {
    const classifier = MAVEN_FILE_CLASSIFIERS.find((value) =>
      name.slice(0, separator).endsWith(`-${value}`),
    );

    if (classifier) return classifier;
  }

  return name.slice(separator + 1);
};

export const fileChecksums = (file, format) =>
  (FILE_CHECKSUMS[format] ?? [])
    .filter(({ key }) => Boolean(file?.[key]))
    .map(({ key, label }) => ({ key, label, value: file[key] }));

export const filesEmptyTitle = (format, versionString) =>
  sprintf(FILES_EMPTY_TITLES[format], { version: versionString });

export const filesEmptyDescription = (format) => FILES_EMPTY_DESCRIPTIONS[format];

export const toCount = (count) => Number(count ?? 0);

export const humanSize = (sizeBytes) => numberToHumanSize(toCount(sizeBytes));

export const humanSizeClamped = (sizeBytes) => numberToHumanSize(Math.max(toCount(sizeBytes), 0));

export const shortDigest = (digest) => {
  if (!digest) return '';

  const [encoded = ''] = digest.split(':').slice(-1);

  return encoded.slice(0, SHORT_DIGEST_LENGTH);
};

export const formattedCount = (count) => formatNumber(toCount(count));

const MANIFEST_REFERRER_KINDS = [
  { types: MANIFEST_SIGNATURE_ARTIFACT_TYPES, kind: MANIFEST_KIND_SIGNATURE },
  { types: MANIFEST_SBOM_ARTIFACT_TYPES, kind: MANIFEST_KIND_SBOM },
  { types: MANIFEST_SLSA_ARTIFACT_TYPES, kind: MANIFEST_KIND_SLSA },
];

export const manifestType = ({ mediaType, artifactType, subjectDigest } = {}) => {
  if (subjectDigest) {
    const match = MANIFEST_REFERRER_KINDS.find(({ types }) => types.includes(artifactType));

    return {
      kind: match?.kind ?? MANIFEST_KIND_REFERRER,
      subjectDigest: shortDigest(subjectDigest),
      artifactType: match ? null : (artifactType ?? null),
    };
  }

  return {
    kind: MANIFEST_INDEX_MEDIA_TYPES.includes(mediaType)
      ? MANIFEST_KIND_INDEX
      : MANIFEST_KIND_IMAGE,
    subjectDigest: null,
    artifactType: null,
  };
};

const COSIGN_TAG_PATTERN = /^(sha256)-([0-9a-f]{64})\.(sig|att|sbom)$/;

const COSIGN_TAG_KINDS = {
  sig: MANIFEST_KIND_COSIGN_SIGNATURE,
  att: MANIFEST_KIND_COSIGN_ATTESTATION,
  sbom: MANIFEST_KIND_COSIGN_SBOM,
};

// The kind and full subject digest named by the first cosign tag (`sha256-<hex>.sig`), or null.
export const cosignTagSubject = (tags) => {
  const match = (tags ?? []).map((tag) => COSIGN_TAG_PATTERN.exec(tag)).find(Boolean);

  if (!match) return null;

  const [, algorithm, encoded, suffix] = match;

  return { kind: COSIGN_TAG_KINDS[suffix], digest: `${algorithm}:${encoded}` };
};

export const manifestDeleteBody = (kind) => {
  switch (kind) {
    case MANIFEST_KIND_INDEX:
      return s__(
        'ArtifactRegistry|This action permanently deletes manifest %{name} and any tags pointing to it. Its child manifests are not deleted and will remain in Artifact Central as untagged, standalone manifests. This action cannot be undone.',
      );
    case MANIFEST_KIND_SIGNATURE:
      return s__(
        'ArtifactRegistry|This action permanently deletes signature %{name} and any tags pointing to it. The image it signs will then verify as unsigned. This action cannot be undone.',
      );
    default:
      return s__(
        'ArtifactRegistry|This action permanently deletes manifest %{name} and any tags pointing to it. This action cannot be undone.',
      );
  }
};

const UNKNOWN_PLATFORM_VALUE = 'unknown';

export const isUnknownPlatform = ({ architecture, os } = {}) =>
  architecture === UNKNOWN_PLATFORM_VALUE && os === UNKNOWN_PLATFORM_VALUE;

export const platformLabel = ({ architecture, os, osVariant } = {}) => {
  const [system, arch, variant] = [os, architecture, osVariant].map((part) => {
    if (typeof part !== 'string') return null;

    const trimmed = part.trim();

    return trimmed && !trimmed.includes('/') && trimmed !== UNKNOWN_PLATFORM_VALUE ? trimmed : null;
  });

  const parts = [system, arch].filter(Boolean);

  // A variant qualifies an architecture, so it is dropped without one rather than read as one.
  if (arch && variant) parts.push(variant);

  return parts.join('/');
};

// Invisible and bidirectional characters a payload could hide or reorder text with. The u flag
// matches an astral one, such as a U+E0041 tag character, as a whole code point.
const INVISIBLE_CHARACTERS = /[\p{Default_Ignorable_Code_Point}\p{Bidi_Control}]/gu;

// Written as text in the character's place, so the result holds none of the set and a payload of
// any size still renders as one text node.
export const labelInvisibleCharacters = (text) =>
  text.replace(
    INVISIBLE_CHARACTERS,
    (character) => `⟨U+${character.codePointAt(0).toString(16).toUpperCase().padStart(4, '0')}⟩`,
  );

// Display only: a parse keeps the last of duplicate keys, moves integer-like keys first and
// rewrites numbers, so the copy action copies `payload` itself. Anything not JSON shows as it is.
export const formatManifestPayload = (payload) => {
  try {
    return JSON.stringify(JSON.parse(payload), null, 2);
  } catch {
    return payload;
  }
};

// AR's message for a read refused by the namespace's state, or null when no error carries one of
// those reason codes.
export const namespaceStateMessage = (error) =>
  error?.graphQLErrors?.find(({ extensions }) =>
    NAMESPACE_STATE_ERROR_CODES.includes(extensions?.code),
  )?.message ?? null;

export const isReadOnlyStatus = (status) => REGISTRY_READ_ONLY_STATUSES.includes(status);

export const isDeleteBlockedStatus = (status) => REGISTRY_DELETE_BLOCKED_STATUSES.includes(status);

export const commitPath = ({ project, gitCommitSha } = {}) =>
  project && gitCommitSha ? projectCommitPath(project.fullPath, gitCommitSha) : null;

// A filter travels through the route query in lowercase rather than in the GraphQL
// enum spelling, because the URL is user-facing and shareable. Translating at that one
// boundary keeps an already-shared link working across an enum rename, and confines the
// enum spelling to the layer that talks to the schema.
export const toFilterQueryValue = (enumValue) => enumValue?.toLowerCase() ?? null;

// An unrecognized value reads as no filter rather than reaching the query, so a
// hand-edited or stale URL renders the unfiltered list instead of an error. Matching
// against the known values, rather than indexing a lookup object, keeps an inherited
// property name such as `constructor` from reading as a match.
export const toFilterEnumValue = (queryValue, enumValues) =>
  enumValues.find((value) => value.toLowerCase() === queryValue) ?? null;

export const toSortEnumValue = ({ sortBy, sortDesc }, columns) =>
  `${columns[sortBy]}_${sortDesc ? 'DESC' : 'ASC'}`;

// A Map rather than an object, so `constructor` resolves to nothing rather than to an
// inherited property.
const TABLE_SORTS = new WeakMap();

const tableSorts = (columns) => {
  if (!TABLE_SORTS.has(columns)) {
    TABLE_SORTS.set(
      columns,
      new Map(
        Object.entries(columns).flatMap(([sortBy, column]) => [
          [`${column}_ASC`, { sortBy, sortDesc: false }],
          [`${column}_DESC`, { sortBy, sortDesc: true }],
        ]),
      ),
    );
  }

  return TABLE_SORTS.get(columns);
};

export const toTableSort = (enumValue, columns) => {
  const sort = tableSorts(columns).get(enumValue);

  // A copy, so the shared entry cannot be written through by whoever holds the sort.
  return sort ? { ...sort } : null;
};

// The name a route gives itself, defined once for the trail and the document title. A
// route naming a dynamic segment reads that segment's param; one whose segment is an
// opaque id names itself through `meta.nameGenerator`, as the other registry SPAs do, and
// falls back to the param until the page publishes something readable.
export const routeName = ({ meta, params }) =>
  meta.useId ? meta.nameGenerator?.() || params[meta.idParam ?? 'id'] : meta.text;

// Prepending each matched route's name to the base title labels the page and updates the
// browser tab and history entry. Pure, so the shell can re-derive it whenever the route or
// a resolved name changes; a router hook could only run once, on navigation. This is not a
// reliable route-change announcement on its own (screen readers announce title changes
// inconsistently on SPA navigation); focus is moved to the view container on each route
// change (see app.vue) to make the change perceivable.
export const buildDocumentTitle = ({ matched, params }, baseTitle) =>
  matched.reduce((title, { meta }) => {
    // The root route holds the Repositories crumb and is matched on every route, so
    // folding its text in would name the SPA root on every page, over a Rails page
    // title that already names it.
    if (meta.skipTitle) return title;

    // `meta.text` is the crumb, which the trail can abbreviate because the crumbs
    // ahead of it carry the rest; `meta.title` is where a route that reads that way
    // names itself in full.
    const text = meta.title ?? routeName({ meta, params });

    return text ? `${text} · ${title}` : title;
  }, baseTitle);

// A container image reference and a registry host both take an address rather than a
// URL, so the scheme comes off. Any scheme, not just http(s), since the origin is
// configuration and nothing constrains it to those two.
export const withoutScheme = (url) => url.replace(/^[a-z][a-z0-9+.-]*:\/\//i, '');

export const buildRegistryClientUrl = ({ clientBaseUrl, handle }) => {
  if (!clientBaseUrl || !handle) return null;

  return joinPaths(clientBaseUrl, handle);
};

// Composed rather than read, because Artifact Registry returns no URL on the repository
// resource and the origin reaches the browser as mount data.
export const buildRepositoryClientUrl = ({ clientBaseUrl, slug, format, name }) => {
  const registryUrl = buildRegistryClientUrl({ clientBaseUrl, handle: slug });
  const formatSegment = REPOSITORY_FORMAT_PATH_SEGMENTS[format];

  if (!registryUrl || !formatSegment || !name) return null;

  return joinPaths(registryUrl, formatSegment, encodeURIComponent(name));
};

export const isRotatingSigningKey = (settings) =>
  Boolean(settings?.secondarySigningKeyId && settings?.secondarySigningKeyFingerprint);

export const repositorySigningKey = ({ kind, format, ...repository } = {}, glFeatures = {}) => {
  const config = REPOSITORY_FORMAT_SIGNING_KEYS[format];
  const isEnabled = availableRepositoryFormats({ glFeatures }).includes(format);

  if (kind !== REPOSITORY_KIND_HOSTED || !config || !isEnabled) return null;

  const settings = repository[config.settingsField];

  return settings?.signingKeyId ? { settings, keyPath: config.keyPath } : null;
};

// Hides NOT_OFFERED until CustomersDot serves the trial (gitlab-org/gitlab#645742), and the
// top-level group reasons off GitLab.com (gitlab-org/ops/artifact-registry#1316).
export const visibleTrial = (trial) => {
  if (trial?.state !== 'NOT_ELIGIBLE') return trial ?? null;

  return window.gon?.dot_com && trial.notEligibleReason !== 'NOT_OFFERED' ? trial : null;
};

export const trialStartOwnerMessage = () =>
  window.gon?.dot_com
    ? s__('ArtifactRegistry|Only an organization administrator can start the trial.')
    : s__('ArtifactRegistry|Only an instance administrator can start the trial.');
