export default (fn) =>
  jest.fn(function run(...args) {
    return Promise.resolve(fn.apply(this, args));
  });
