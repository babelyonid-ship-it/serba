// Reports `class` or `style` on a component whose `.vue` file sets `inheritAttrs: false`.
// On Vue 3, `$attrs` holds `class` and `style`, so the child must bind them itself.
// @vue/compat instead keeps them out of `$attrs` and puts them on the child's root,
// so the output changes when the `INSTANCE_ATTRS_CLASS_STYLE` compat flag is turned off.

import { readFileSync, statSync } from 'node:fs';
import { resolve } from 'eslint-plugin-import-x/utils';
import { babelParse, parse } from 'vue/compiler-sfc';
import { defineTemplateBodyVisitor } from './utils/eslint_parsing_utils.mjs';
import { findOption, getComponentOptions, toKebabCase } from './utils/component_options.mjs';

// Keyed by mtime, so an editor's long-running ESLint server sees edits to the child.
const cache = new Map();

function readInheritAttrsFalse(file) {
  const { script } = parse(readFileSync(file, 'utf8')).descriptor;
  if (!script) return false;

  let body;
  try {
    ({ body } = babelParse(script.content, { sourceType: 'module', plugins: ['estree'] }).program);
  } catch {
    // Linting the child itself reports its syntax error.
    return false;
  }
  const exportDefault = body.find((node) => node.type === 'ExportDefaultDeclaration');
  const option = exportDefault && findOption(getComponentOptions(exportDefault), 'inheritAttrs');
  return option?.value.type === 'Literal' && option.value.value === false;
}

function inheritAttrsFalse(file) {
  const { mtimeMs } = statSync(file);
  const cached = cache.get(file);
  if (cached?.mtimeMs === mtimeMs) return cached.result;

  const result = readInheritAttrsFalse(file);
  cache.set(file, { mtimeMs, result });
  return result;
}

function classOrStyleAttribute(element) {
  return element.startTag.attributes.find((attribute) => {
    const name = attribute.directive
      ? attribute.key.name.name === 'bind' && attribute.key.argument?.name
      : attribute.key.name;
    return name === 'class' || name === 'style';
  });
}

export const vue3NoClassOnInheritAttrsFalse = {
  meta: {
    type: 'problem',
    docs: {
      description:
        'Disallow `class` and `style` on components that set `inheritAttrs: false`, ' +
        'because their root renders differently once the `INSTANCE_ATTRS_CLASS_STYLE` compat flag is off.',
    },
    schema: [],
    messages: {
      classOnInheritAttrsFalse:
        '`{{source}}` sets `inheritAttrs: false`, so do not pass it `{{attribute}}`. ' +
        'Vue 3 puts `class` and `style` in `$attrs`, but @vue/compat puts them on the root. ' +
        'To fix it, do one of these:\n' +
        '1. Remove `inheritAttrs: false` from the child, if it binds `$attrs` on its root.\n' +
        '2. Add a prop to the child for the class, and bind the prop where the class belongs.\n' +
        '3. Put the class on the root of the child.',
    },
  },

  create(context) {
    const defaultImports = new Map();
    const constants = new Map();
    const components = new Map();

    const findSource = (node) => {
      switch (node?.type) {
        case 'Identifier':
          return defaultImports.get(node.name) ?? findSource(constants.get(node.name));
        case 'ImportExpression':
          return typeof node.source.value === 'string' ? node.source.value : undefined;
        case 'ArrowFunctionExpression':
          return findSource(node.body);
        case 'CallExpression':
          return node.arguments.map((argument) => findSource(argument)).find(Boolean);
        case 'ObjectExpression':
          return findSource(findOption(node, 'loader')?.value);
        default:
          return undefined;
      }
    };

    return defineTemplateBodyVisitor(
      context,
      {
        VElement(element) {
          const source = findSource(components.get(element.rawName));
          if (!source?.endsWith('.vue')) return;

          const attribute = classOrStyleAttribute(element);
          if (!attribute) return;

          // Uses the `import-x/resolver-next` setting, so aliases come from the rspack config.
          const file = resolve(source, context);
          if (file && inheritAttrsFalse(file)) {
            context.report({
              node: attribute,
              messageId: 'classOnInheritAttrsFalse',
              data: { source, attribute: context.sourceCode.getText(attribute.key) },
            });
          }
        },
      },
      {
        // The template is linted after the script, so a `const` declared below the component
        // options is known by the time `findSource` reads it.
        VariableDeclarator(node) {
          if (node.parent.parent.type === 'Program' && node.id.type === 'Identifier') {
            constants.set(node.id.name, node.init);
          }
        },
        ImportDeclaration(node) {
          const specifier = node.specifiers.find(({ type }) => type === 'ImportDefaultSpecifier');
          if (specifier) defaultImports.set(specifier.local.name, node.source.value);
        },
        ExportDefaultDeclaration(node) {
          const option = findOption(getComponentOptions(node), 'components');
          if (option?.value.type !== 'ObjectExpression') return;

          option.value.properties.forEach((property) => {
            const name = property.key?.name ?? property.key?.value;
            if (!name) return;
            components.set(name, property.value);
            components.set(toKebabCase(name), property.value);
          });
        },
      },
    );
  },
};
