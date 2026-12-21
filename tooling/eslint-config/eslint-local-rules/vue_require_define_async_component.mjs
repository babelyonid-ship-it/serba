export const DEFINE_ASYNC_COMPONENT_MESSAGE =
  'Wrap this async component loader in defineAsyncComponent() from vue. Vue 3 without compat treats a plain function as a functional component and renders the returned promise as "[object Promise]".';

const getStaticSource = (node) => {
  if (node.type === 'Literal') return node.value;
  if (node.type === 'TemplateLiteral' && !node.expressions.length)
    return node.quasis[0].value.cooked;
  return null;
};

const isVueImport = (node) => {
  if (node?.type !== 'ImportExpression') return false;
  const source = getStaticSource(node.source);
  return typeof source === 'string' && source.endsWith('.vue');
};

const findVariable = (scope, name) => {
  for (let current = scope; current; current = current.upper) {
    const variable = current.set.get(name);
    if (variable) return variable;
  }
  return null;
};

const getReturned = (fn) => {
  if (fn.body.type !== 'BlockStatement') return fn.body;
  const { body } = fn.body;
  return body.length === 1 && body[0].type === 'ReturnStatement' ? body[0].argument : null;
};

const isFunction = (node) =>
  node?.type === 'ArrowFunctionExpression' || node?.type === 'FunctionExpression';

// `visiting` holds the functions on the current path, so a const that calls itself ends.
const loadsVueComponent = (fn, sourceCode, visiting = new Set()) => {
  const returned = getReturned(fn);
  if (!returned || visiting.has(fn)) return false;

  // `loadChild()`, where `loadChild` is a loader const, so that a wrapper such as
  // `Child: () => loadChild()` is reported like the loader itself.
  const isLoaderConstCall = (node, scope) => {
    if (node?.type !== 'CallExpression' || node.callee.type !== 'Identifier') return false;
    const [def] = findVariable(scope, node.callee.name)?.defs ?? [];
    const init = def?.type === 'Variable' ? def.node.init : null;
    return isFunction(init) && !init.params.length && loadsVueComponent(init, sourceCode, visiting);
  };
  const isVueLoad = (node, scope) => isVueImport(node) || isLoaderConstCall(node, scope);
  const isVueLoadOrChain = (node, scope) =>
    isVueLoad(node, scope) ||
    (node?.type === 'CallExpression' &&
      node.callee.type === 'MemberExpression' &&
      isVueLoadOrChain(node.callee.object, scope));

  visiting.add(fn);
  try {
    const scope = sourceCode.getScope(fn);
    if (isVueLoadOrChain(returned, scope)) return true;
    if (returned.type === 'Identifier') {
      const variable = findVariable(scope, returned.name);
      const [def] = variable?.defs ?? [];
      return def?.type === 'Variable' && isVueLoadOrChain(def.node.init, variable.scope);
    }
    return false;
  } finally {
    visiting.delete(fn);
  }
};

const getKeyName = (property) => property.key.name ?? property.key.value;

const isDefineAsyncComponentCall = (node) =>
  node?.type === 'CallExpression' &&
  (node.callee.name === 'defineAsyncComponent' ||
    node.callee.property?.name === 'defineAsyncComponent');

const getContainer = (property) => property.parent.parent;

const hasPath = (object) =>
  object.properties.some(
    (property) => property.type === 'Property' && getKeyName(property) === 'path',
  );

// vue-router takes plain loaders, and every route record has a `path`:
// `{ path: '/x', component: () => import('x.vue') }`, or a named view in `components: { … }`.
const isRouteComponent = (property) => {
  if (getKeyName(property) === 'component') return hasPath(property.parent);
  const container = getContainer(property);
  return (
    container.type === 'Property' &&
    getKeyName(container) === 'components' &&
    hasPath(container.parent)
  );
};

const isLoaderOption = (property) =>
  getKeyName(property) === 'loader' && isDefineAsyncComponentCall(getContainer(property));

// A call such as `loadChild()` only starts the import, for example to preload it, so Vue never
// gets the function to render.
const isWrappedRoutedOrCalled = (identifier) => {
  const { parent } = identifier;
  if (parent.type === 'CallExpression' && parent.callee === identifier) return true;
  if (isDefineAsyncComponentCall(parent)) return parent.arguments[0] === identifier;
  return (
    parent.type === 'Property' &&
    parent.value === identifier &&
    (isRouteComponent(parent) || isLoaderOption(parent))
  );
};

const isOnlyWrappedRoutedOrCalled = (declarator, sourceCode) => {
  const [variable] = sourceCode.getDeclaredVariables(declarator);
  const reads = variable?.references.filter((reference) => reference.isRead()) ?? [];
  return reads.length > 0 && reads.every(({ identifier }) => isWrappedRoutedOrCalled(identifier));
};

// These render the component they get, so a plain loader there renders as a functional component.
const RENDERING_CALLS = new Set(['initSimpleApp', 'h', 'createElement']);

const isRenderingCall = (node) =>
  node.type === 'CallExpression' &&
  RENDERING_CALLS.has(node.callee.name ?? node.callee.property?.name);

/**
 * Reports a plain async component loader, such as `Child: () => import('./child.vue')`.
 * @vue/compat wraps such a loader when it renders, which hides the problem until compat is off.
 *
 * Only loaders stored in a variable or an object property, or passed to a function that renders
 * them, such as `initSimpleApp()`, are reported. A loader passed to another function, such as
 * `memoize()`, is usually awaited by the code, not rendered.
 */
export const vueRequireDefineAsyncComponent = {
  meta: {
    type: 'problem',
    docs: {
      description: 'require defineAsyncComponent() around async component loaders',
    },
    schema: [],
  },
  create(context) {
    const report = (node) => context.report({ node, message: DEFINE_ASYNC_COMPONENT_MESSAGE });

    const check = (fn) => {
      if (fn.params.length || !loadsVueComponent(fn, context.sourceCode)) return;

      const { parent } = fn;
      if (parent.type === 'VariableDeclarator' && parent.init === fn) {
        if (!isOnlyWrappedRoutedOrCalled(parent, context.sourceCode)) report(fn);
        return;
      }
      if (isRenderingCall(parent)) {
        report(fn);
        return;
      }
      if (parent.type !== 'Property' || parent.value !== fn) return;
      if (isRouteComponent(parent) || isLoaderOption(parent)) return;
      const container = getContainer(parent);
      const containerKey = container.type === 'Property' ? getKeyName(container) : null;
      if (containerKey === 'methods') return;
      // Vue renders a `components:` entry, so a method shorthand there is a loader too.
      if (parent.method && containerKey !== 'components') return;
      report(fn);
    };

    return {
      ArrowFunctionExpression: check,
      FunctionExpression: check,
    };
  },
};
