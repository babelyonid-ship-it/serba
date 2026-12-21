import { pick } from 'lodash-es';
import { Document, LineCounter, isAlias, isMap, parseDocument, visit } from 'yaml';
import { s__, sprintf } from '~/locale';
import { STAGE_DEFAULT_FLOW_REFERENCES, STAGE_REVIEW, STAGES } from './constants';

const SCHEMA_KEY = 'schema';
const SCHEMA_VERSION = 2;
const NAME_KEY = 'name';
const DESCRIPTION_KEY = 'description';
const VISIBILITY_KEY = 'visibility';
const STATUS_KEY = 'status';
const STAGES_KEY = 'stages';
const ENABLED_KEY = 'enabled';
const MANUAL_KEY = 'manual';
const CHECKPOINT_KEY = 'checkpoint';

const PLAN_APPROVED_KEY = 'plan_approved';

const DETAIL_KEYS = [NAME_KEY, DESCRIPTION_KEY, VISIBILITY_KEY];

// The blocks the editor writes into. Anything else in the file is left where it is.
const WRITABLE_KEYS = [STATUS_KEY, STAGES_KEY];

const DEFAULT_INDENT = 2;

const isBlank = (value) => value === undefined || value === null || value === '';

const isAbsent = (value) => value === undefined || value === null;

const isMapping = (value) => typeof value === 'object' && value !== null && !Array.isArray(value);

const asObject = (value) => (isMapping(value) ? value : {});

// Review always has a checkpoint (ADR 003), so leaving it out means true.
const readStage = (name, statuses, settings) => {
  const stage = asObject(settings[name]);

  return {
    name,
    enabled: stage[ENABLED_KEY] === true,
    status: statuses[name] ?? '',
    manual: stage[MANUAL_KEY] === true,
    checkpoint:
      name === STAGE_REVIEW ? stage[CHECKPOINT_KEY] !== false : stage[CHECKPOINT_KEY] === true,
    flow: stage.flow ?? null,
    markMergeRequestsReady: stage.mark_merge_requests_ready === true,
    metadata: isMapping(stage.metadata) ? stage.metadata : null,
  };
};

const readReview = (settings) => {
  const review = asObject(settings[STAGE_REVIEW]);

  return {
    reviewer: review.reviewer ?? '',
    maxFixRuns: review.max_fix_runs ?? null,
  };
};

const mappingError = (key) =>
  sprintf(s__('DapSoftwareFactory|The `%{key}` key of the configuration must be a mapping.'), {
    key,
  });

// Every key the editor writes has to hold the kind of value the editor can write back. Rejecting
// the file is the only way to avoid replacing something the author put there by hand.
const findTypeError = (config) => {
  const invalidBlock = WRITABLE_KEYS.find(
    (key) => !isAbsent(config[key]) && !isMapping(config[key]),
  );

  if (invalidBlock) return mappingError(invalidBlock);

  const settings = asObject(config[STAGES_KEY]);
  const invalidStage = Object.keys(settings).find(
    (name) => !isAbsent(settings[name]) && !isMapping(settings[name]),
  );

  if (invalidStage) return mappingError(`${STAGES_KEY}.${invalidStage}`);

  const statuses = asObject(config[STATUS_KEY]);
  const invalidStatus = [...STAGES, PLAN_APPROVED_KEY].find(
    (name) => !isAbsent(statuses[name]) && typeof statuses[name] !== 'string',
  );

  if (invalidStatus) {
    return sprintf(
      s__('DapSoftwareFactory|The `%{key}` key of the configuration must be the name of a status.'),
      { key: `${STATUS_KEY}.${invalidStatus}` },
    );
  }

  return null;
};

// Anchors and aliases are invisible in the plain object the type checks read, because it resolves
// them. Writing to a node that an alias points at changes a stage the author did not edit, and
// writing to the alias itself drops the settings it stood for. Only the blocks the editor writes
// are checked, so an anchor anywhere else in the file is left alone.
const findSharedNode = (doc) =>
  [...WRITABLE_KEYS, ...DETAIL_KEYS].find((key) => {
    if (!doc.has(key)) return false;

    let shared = false;

    visit(doc.get(key, true), {
      Node: (_, node) => {
        if (isAlias(node) || node.anchor) {
          shared = true;
          return visit.BREAK;
        }

        return undefined;
      },
    });

    return shared;
  });

// How far the file indents one block inside another, read from the first block mapping rather
// than from the first indented line, which can belong to a block scalar or a comment and is not
// the indent of anything. Sequences are skipped, because `- a` may sit in its parent's column.
const indentOf = (doc, lineCounter) => {
  const column = (node) => lineCounter.linePos(node.range[0]).col;
  let indent = null;

  visit(doc, {
    Pair: (_, { key, value }) => {
      if (!key?.range || !isMap(value) || value.flow || !value.items.length) return undefined;

      indent = column(value.items[0].key) - column(key);
      return visit.BREAK;
    },
  });

  return indent > 0 ? indent : DEFAULT_INDENT;
};

// An empty file, or one holding only comments, is a factory with no stages rather than an error.
const getDocument = (content) => {
  const lineCounter = new LineCounter();
  const doc = parseDocument(content ?? '', { lineCounter });

  if (doc.errors.length) {
    return { doc, error: doc.errors.map(({ message }) => message).join('\n') };
  }

  let data;

  try {
    data = doc.toJS();
  } catch (e) {
    // An alias with no anchor, and the guard against expanding one too many times, are raised
    // rather than collected in `doc.errors`. Callers are promised a problem back, not a throw.
    return { doc, error: e.message };
  }

  if (!isAbsent(data) && !isMapping(data)) {
    return { doc, error: s__('DapSoftwareFactory|The configuration must be a mapping.') };
  }

  const config = asObject(data);

  // Writing schema 2 keys into a file of another version mixes the two shapes. An empty file has
  // nothing to mix. The backend validator says what is wrong with the version.
  if (Object.keys(config).length && config[SCHEMA_KEY] !== SCHEMA_VERSION) {
    return {
      doc,
      error: s__(
        'DapSoftwareFactory|The configuration is not a `schema: 2` file. Edit the file in the repository to update it.',
      ),
    };
  }

  const indent = indentOf(doc, lineCounter);
  const sharedKey = findSharedNode(doc);
  const error =
    findTypeError(config) ??
    (sharedKey
      ? sprintf(
          s__(
            'DapSoftwareFactory|The `%{key}` key of the configuration uses a YAML anchor or alias. Edit the file in the repository to change it.',
          ),
          { key: sharedKey },
        )
      : null);

  return { doc, config, error, indent };
};

// Stringifying with the default options reflows the whole file: it folds long lines, re-indents
// every block, and rewrites CRLF line endings.
const stringify = (doc, content, indent = DEFAULT_INDENT) => {
  const result = doc.toString({ indent, lineWidth: 0 });

  return content?.includes('\r\n') ? result.replace(/\n/g, '\r\n') : result;
};

const mutate = (content, fn) => {
  const { doc, error, indent } = getDocument(content);

  if (error) {
    throw new Error(error);
  }

  // Only an empty file gets past `getDocument` without a schema, and without one it would be
  // refused once edited.
  if (!doc.has(SCHEMA_KEY)) {
    if (isMap(doc.contents)) doc.contents.flow = false;
    doc.set(SCHEMA_KEY, SCHEMA_VERSION);
  }

  fn(doc);

  return stringify(doc, content, indent);
};

// `setIn` throws when a key along the path holds anything other than a collection, which an empty
// block does. An empty mapping also stringifies as `{}`, so give it back its block style before
// adding a key to it.
const ensureMapAt = (doc, path) =>
  path.forEach((_, index) => {
    const at = path.slice(0, index + 1);
    const node = doc.getIn(at, true);

    if (!isMap(node)) {
      const map = doc.createNode({});

      // The replaced node takes its comment with it, so carry it onto the block that lands here.
      map.commentBefore = node?.comment;
      doc.setIn(at, map);
    } else if (node.items.length === 0) {
      node.flow = false;
    }
  });

// `deleteIn` throws rather than doing nothing when the path does not lead anywhere.
const deleteAt = (doc, path) => {
  if (doc.hasIn(path)) {
    doc.deleteIn(path);
  }
};

const setAt = (doc, path, value) => {
  ensureMapAt(doc, path.slice(0, -1));
  doc.setIn(path, value);
};

const deleteIfEmpty = (doc, path) => {
  const node = doc.getIn(path, true);

  if (isMap(node) && node.items.length === 0) {
    deleteAt(doc, path);
  }
};

const applyChanges = (doc, path, changes) =>
  Object.entries(changes).forEach(([key, value]) => {
    if (isBlank(value)) {
      deleteAt(doc, [...path, key]);
    } else {
      setAt(doc, [...path, key], value);
    }
  });

const setStatus = (doc, key, status) => {
  if (isBlank(status)) {
    deleteAt(doc, [STATUS_KEY, key]);
  } else {
    setAt(doc, [STATUS_KEY, key], status);
  }
};

const writeStage = (doc, stageName, { status, [ENABLED_KEY]: enabled, ...settings }) => {
  const path = [STAGES_KEY, stageName];

  if (status !== undefined) setStatus(doc, stageName, status);

  applyChanges(
    doc,
    path,
    enabled === undefined ? settings : { [ENABLED_KEY]: enabled, ...settings },
  );
  deleteIfEmpty(doc, path);
  deleteIfEmpty(doc, [STAGES_KEY]);
};

export const parseFactoryConfiguration = (content) => {
  const { config, error } = getDocument(content);
  const data = error ? {} : config;
  const statuses = asObject(data[STATUS_KEY]);
  const settings = asObject(data[STAGES_KEY]);

  return {
    error: error ?? null,
    schema: data[SCHEMA_KEY] ?? null,
    name: data[NAME_KEY] ?? '',
    description: data[DESCRIPTION_KEY] ?? '',
    visibility: data[VISIBILITY_KEY] ?? '',
    stages: error ? [] : STAGES.map((name) => readStage(name, statuses, settings)),
    planApprovedStatus: statuses[PLAN_APPROVED_KEY] ?? '',
    review: readReview(settings),
  };
};

export const updateFactoryDetails = (content, changes) =>
  mutate(content, (doc) => applyChanges(doc, [], pick(changes, DETAIL_KEYS)));

export const updateStage = (content, stageName, changes = {}) =>
  mutate(content, (doc) => writeStage(doc, stageName, changes));

export const enableStage = (content, stageName, changes = {}) =>
  updateStage(content, stageName, { ...changes, [ENABLED_KEY]: true });

// A disabled stage can keep its status, but settings on it are a warning (ADR 003).
export const disableStage = (content, stageName) =>
  mutate(content, (doc) => {
    deleteAt(doc, [STAGES_KEY, stageName]);
    deleteIfEmpty(doc, [STAGES_KEY]);
  });

export const updatePlanApprovedStatus = (content, status) =>
  mutate(content, (doc) => setStatus(doc, PLAN_APPROVED_KEY, status));

export const updateReview = (content, changes) =>
  mutate(content, (doc) => {
    applyChanges(doc, [STAGES_KEY, STAGE_REVIEW], changes);
    deleteIfEmpty(doc, [STAGES_KEY, STAGE_REVIEW]);
    deleteIfEmpty(doc, [STAGES_KEY]);
  });

export const findDefaultFlowId = (flows, stageName) => {
  const reference = STAGE_DEFAULT_FLOW_REFERENCES[stageName];

  if (!reference) return null;

  return (
    flows.find(({ foundationalFlowReference }) => foundationalFlowReference === reference)?.id ??
    null
  );
};

export const runsFlow = ({ enabled, manual }) => enabled && !manual;

export const findNextEnabledStage = (stages, stageName) => {
  const index = stages.findIndex(({ name }) => name === stageName);

  if (index < 0) return null;

  return stages.slice(index + 1).find(({ enabled }) => enabled) ?? null;
};

// The backend rejects a status shared with a stage that runs a flow, and a stage the page turns
// on runs one, so every enabled stage's status counts as used.
export const findUnusedStatus = (stages, statusNames, stageName) => {
  const used = new Set(
    stages
      .filter(({ name, enabled }) => name !== stageName && enabled)
      .map(({ status }) => status?.toLowerCase())
      .filter(Boolean),
  );

  return statusNames.find((status) => !used.has(status.toLowerCase())) ?? '';
};

// A new file enables no stage, so it starts with nothing to fix.
export const buildTemplate = (name = '') =>
  stringify(
    new Document({
      [SCHEMA_KEY]: SCHEMA_VERSION,
      [NAME_KEY]: name,
    }),
  );
