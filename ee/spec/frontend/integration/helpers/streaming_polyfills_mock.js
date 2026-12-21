import { ReadableStream } from 'node:stream/web';

const { toPolyfillReadable: toPolyfill } = jest.requireActual('~/streaming/polyfills');

// The harness fetch (`@whatwg-node/fetch`) answers with a body that has no `getReader`, which
// the web streams adapter requires. It is async iterable, so read it into a web stream.
export const toPolyfillReadable = (body) => toPolyfill(ReadableStream.from(body));
