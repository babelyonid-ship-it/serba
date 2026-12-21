import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { RuleTester } from 'eslint';
import vueParser from 'vue-eslint-parser';
import { afterAll } from 'vitest';
import { vue3NoClassOnInheritAttrsFalse } from '../../../../../tooling/eslint-config/eslint-local-rules/vue3_no_class_on_inherit_attrs_false';

const dir = mkdtempSync(path.join(tmpdir(), 'vue3-no-class-on-inherit-attrs-false-'));
const filename = path.join(dir, 'parent.vue');

afterAll(() => {
  rmSync(dir, { recursive: true, force: true });
});

writeFileSync(
  path.join(dir, 'no_inherit.vue'),
  `<script>
export default {
  inheritAttrs: false,
};
</script>`,
);
writeFileSync(
  path.join(dir, 'inherit.vue'),
  `<script>
export default {
  inheritAttrs: true,
  computed: {
    options() {
      return { inheritAttrs: false };
    },
  },
};
</script>`,
);
writeFileSync(
  path.join(dir, 'unparsable.vue'),
  `<script>
export default {
</script>`,
);

const parent = (template, source = './no_inherit.vue') => `<script>
import Child from '${source}';

export default { components: { Child } };
</script>
<template>
  ${template}
</template>`;

const registered = (components, { before = '', after = '' } = {}) => `<script>
import { defineAsyncComponent } from 'vue';
import Child from './no_inherit.vue';
${before}
export default { components: { ${components} } };
${after}
</script>
<template>
  <alias class="gl-mt-2" />
</template>`;

const classError = {
  messageId: 'classOnInheritAttrsFalse',
  data: { source: './no_inherit.vue', attribute: 'class' },
};

const ruleTester = new RuleTester({
  languageOptions: { parser: vueParser, ecmaVersion: 2022, sourceType: 'module' },
});

ruleTester.run('vue3-no-class-on-inherit-attrs-false', vue3NoClassOnInheritAttrsFalse, {
  valid: [
    { filename, code: parent('<child title="x" />') },
    { filename, code: parent('<child :wrapper-class="classes" />') },
    { filename, code: parent('<child class="gl-mt-2" />', './inherit.vue') },
    { filename, code: parent('<child class="gl-mt-2" />', './missing.vue') },
    { filename, code: parent('<child class="gl-mt-2" />', './unparsable.vue') },
    { filename, code: parent('<div class="gl-mt-2"><child /></div>') },
    { filename, code: registered('Other: Child') },
    { filename, code: registered('Alias: () => import(source)') },
    { filename, code: registered('Alias', { before: "const Alias = { name: 'Alias' };" }) },
  ],
  invalid: [
    {
      filename,
      code: registered('Alias', {
        before: "const Alias = defineAsyncComponent(() => import('./no_inherit.vue'));",
      }),
      errors: [classError],
    },
    {
      filename,
      code: registered('Alias: Loader', {
        after: "const Loader = () => import('./no_inherit.vue');",
      }),
      errors: [classError],
    },
    { filename, code: registered('Alias: Child'), errors: [classError] },
    { filename, code: registered("Alias: () => import('./no_inherit.vue')"), errors: [classError] },
    {
      filename,
      code: registered("Alias: defineAsyncComponent(() => import('./no_inherit.vue'))"),
      errors: [classError],
    },
    {
      filename,
      code: registered("Alias: defineAsyncComponent({ loader: () => import('./no_inherit.vue') })"),
      errors: [classError],
    },
    {
      filename,
      code: parent('<child class="gl-mt-2" />'),
      errors: [
        {
          messageId: 'classOnInheritAttrsFalse',
          data: { source: './no_inherit.vue', attribute: 'class' },
        },
      ],
    },
    {
      filename,
      code: parent('<Child :class="classes" />'),
      errors: [
        {
          messageId: 'classOnInheritAttrsFalse',
          data: { source: './no_inherit.vue', attribute: ':class' },
        },
      ],
    },
    {
      filename,
      code: parent('<child v-bind:style="styles" />'),
      errors: [
        {
          messageId: 'classOnInheritAttrsFalse',
          data: { source: './no_inherit.vue', attribute: 'v-bind:style' },
        },
      ],
    },
  ],
});
