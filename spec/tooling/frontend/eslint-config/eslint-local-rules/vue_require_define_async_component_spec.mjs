import { RuleTester } from 'eslint';
import vueEslintParser from 'vue-eslint-parser';
import {
  vueRequireDefineAsyncComponent,
  DEFINE_ASYNC_COMPONENT_MESSAGE,
} from '../../../../../tooling/eslint-config/eslint-local-rules/vue_require_define_async_component';

const ruleTester = new RuleTester({
  languageOptions: {
    parser: vueEslintParser,
    ecmaVersion: 2022,
    sourceType: 'module',
  },
});

const errors = [{ message: DEFINE_ASYNC_COMPONENT_MESSAGE }];

ruleTester.run('vue-require-define-async-component', vueRequireDefineAsyncComponent, {
  valid: [
    {
      name: 'a loader in defineAsyncComponent()',
      code: `const Child = defineAsyncComponent(() => import('./child.vue'));`,
    },
    {
      name: 'a loader in Vue.defineAsyncComponent()',
      code: `const Child = Vue.defineAsyncComponent(() => import('./child.vue'));`,
    },
    {
      name: 'a loader in the options of defineAsyncComponent()',
      code: `const Child = defineAsyncComponent({ loader: () => import('./child.vue'), onError() {} });`,
    },
    {
      name: 'a loader of a module that is not a component',
      code: `const languages = { js: () => import('highlight.js/lib/languages/javascript') };`,
    },
    {
      name: 'a loader of a .js file',
      code: `const loadUtils = () => import('./utils.js');`,
    },
    {
      name: 'a route component, which vue-router loads',
      code: `const routes = [{ path: '/', component: () => import('./page.vue') }];`,
    },
    {
      name: 'a named view of a route, which vue-router loads',
      code: `const routes = [{ path: '/', components: { default: () => import('./page.vue') } }];`,
    },
    {
      name: 'a loader passed to another function, which the code awaits',
      code: `const loadTable = memoize(() => import('./table.vue'));`,
    },
    {
      name: 'a loader in a const that only defineAsyncComponent() reads',
      code: `
const loadChild = () => import('./child.vue');
export default { components: { Child: defineAsyncComponent(loadChild) } };
      `,
    },
    {
      name: 'a loader in a const that only the loader option of defineAsyncComponent() reads',
      code: `
const loader = () => import('./child.vue');
const Child = defineAsyncComponent({ loader });
      `,
    },
    {
      name: 'a loader in a const that defineAsyncComponent() reads and the code calls to preload',
      code: `
const loadChild = () => import('./child.vue');
export default {
  components: { Child: defineAsyncComponent({ loader: loadChild, delay: 0 }) },
  mounted() { requestIdleCallback(() => loadChild()); },
};
      `,
    },
    {
      name: 'a function in components that calls a const that calls itself',
      code: `
const load = () => load();
export default { components: { Child: () => load() } };
      `,
    },
    {
      name: 'a loader in a const that only a route reads',
      code: `
const Page = () => import('./page.vue');
const routes = [{ path: '/', component: Page }, { path: '/x', components: { default: Page } }];
      `,
    },
    {
      name: 'a loader in methods, which the code awaits',
      code: `export default { methods: { loadModal: () => import('./modal.vue') } };`,
    },
    {
      name: 'a method shorthand outside components',
      code: `const loaders = { loadModal() { return import('./modal.vue'); } };`,
    },
    {
      name: 'a wrapped loader in the components of an SFC',
      filename: 'test.vue',
      code: `
<script>
import { defineAsyncComponent } from 'vue';

export default {
  components: {
    Child: defineAsyncComponent(() => import('./child.vue')),
  },
};
</script>
      `,
    },
  ],
  invalid: [
    {
      name: 'a loader in a const that is also read outside defineAsyncComponent()',
      code: `
const loadChild = () => import('./child.vue');
export default { components: { Child: defineAsyncComponent(loadChild), Other: loadChild } };
      `,
      errors,
    },
    {
      name: 'a loader in a const that the code calls and also puts in components unwrapped',
      code: `
const loadChild = () => import('./child.vue');
export default { components: { Child: loadChild }, mounted() { loadChild(); } };
      `,
      errors,
    },
    {
      name: 'a function in components that calls a loader in a const',
      code: `
const loadChild = () => import('./child.vue');
export default { components: { Child: () => loadChild() } };
      `,
      errors,
    },
    {
      name: 'a function in components that calls a loader in a const and picks the default export',
      code: `
const loadChild = () => import('./child.vue');
export default { components: { Child: () => loadChild().then((m) => m.default) } };
      `,
      errors,
    },
    {
      name: 'a function in components that calls a loader const that picks the default export',
      code: `
const loadChild = () => import('./child.vue').then((m) => m.default);
export default { components: { Child: () => loadChild() } };
      `,
      errors,
    },
    {
      name: 'a function in components that returns a promise from a loader in a const',
      code: `
const loadChild = () => import('./child.vue');
const childPromise = loadChild();
export default { components: { Child: () => childPromise } };
      `,
      errors,
    },
    {
      name: 'a function in components that returns a promise from a loader const that picks the default export',
      code: `
const loadChild = () => import('./child.vue');
const childPromise = loadChild().then((m) => m.default);
export default { components: { Child: () => childPromise } };
      `,
      errors,
    },
    {
      name: 'a function in components that chains two calls onto a loader in a const',
      code: `
const loadChild = () => import('./child.vue');
export default { components: { Child: () => loadChild().then((m) => m.default).catch(() => {}) } };
      `,
      errors,
    },
    {
      name: 'a loader that chains two calls onto the import',
      code: `const Child = () => import('./child.vue').then((m) => m.default).catch(() => {});`,
      errors,
    },
    {
      name: 'a function passed to initSimpleApp() that calls a loader in a const',
      code: `
const loadApp = () => import('./app.vue');
initSimpleApp('#el', () => loadApp());
      `,
      errors,
    },
    {
      name: 'a loader passed to initSimpleApp(), which renders it',
      code: `initSimpleApp('#el', () => import('./app.vue'));`,
      errors,
    },
    {
      name: 'a loader passed to h(), which renders it',
      code: `const render = () => h(() => import('./child.vue'));`,
      errors,
    },
    {
      name: 'an arrow function in a const',
      code: `const Child = () => import('./child.vue');`,
      errors,
    },
    {
      name: 'a function expression in a const',
      code: `const Child = function () { return import('./child.vue'); };`,
      errors,
    },
    {
      name: 'a loader that picks the default export',
      code: `const Child = () => import('./child.vue').then((m) => m.default);`,
      errors,
    },
    {
      name: 'a template literal source',
      code: 'const Child = () => import(`./child.vue`);',
      errors,
    },
    {
      name: 'a loader in an object map',
      code: `const tokens = { weight: () => import('./weight_token.vue') };`,
      errors,
    },
    {
      name: 'a component next to a name, which is not a route',
      code: `initVueApp({ el, name: 'Root', component: () => import('./app.vue') });`,
      errors,
    },
    {
      name: 'a method shorthand in components',
      code: `export default { components: { Child() { return import('./child.vue'); } } };`,
      errors,
    },
    {
      name: 'a loader that returns a promise started when the module loaded',
      code: `
const childPromise = import('./child.vue');
export default { components: { Child: () => childPromise } };
      `,
      errors,
    },
    {
      name: 'a plain loader in the components of an SFC',
      filename: 'test.vue',
      code: `
<script>
export default {
  components: {
    Child: () => import('./child.vue'),
  },
};
</script>
      `,
      errors,
    },
  ],
});
