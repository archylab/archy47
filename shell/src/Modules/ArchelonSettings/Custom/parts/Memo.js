.pragma library
// What a component remembers while Settings is open: which line is expanded, what was
// typed in a search box. The page rebuilds its rows when any value on it changes, which
// makes the components again; they read their state back from here.
var store = {};

function get(key, fallback) {
    return Object.prototype.hasOwnProperty.call(store, key) ? store[key] : fallback;
}

function put(key, value) {
    store[key] = value;
    return value;
}
