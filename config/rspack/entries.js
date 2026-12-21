const { baseEntryPoints } = require('../helpers/entry_points');
const { generateEntries } = require('../rspack.helpers');

const { entries: pageEntries, entriesState } = generateEntries();

const entries = { ...baseEntryPoints, ...pageEntries };
const { autoEntriesCount } = entriesState;

module.exports = { entries, autoEntriesCount };
