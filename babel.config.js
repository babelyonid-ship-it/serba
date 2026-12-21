if (process.env.DEBUG_BABEL_ENV === 'true') {
  console.debug(`BABEL_ENV inside Babel config is: ${process.env.BABEL_ENV}`);
}

// Only Jest loads this file. Rspack compiles with swc, and Storybook does not read it.
module.exports = {
  presets: [['@babel/preset-env', { targets: { node: 'current' } }]],
  sourceType: 'unambiguous',
};
