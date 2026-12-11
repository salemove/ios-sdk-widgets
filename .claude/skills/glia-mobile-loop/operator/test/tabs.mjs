// Test helper: prints the page tabs of a Chrome debugging endpoint, one URL per line.
// usage: node test/tabs.mjs http://127.0.0.1:<port>
const base = process.argv[2];
const res = await fetch(`${base}/json/list`);
const tabs = (await res.json()).filter((t) => t.type === 'page');
for (const t of tabs) console.log(t.url);
