import { encrypt } from "npm:octagonal-wheels@0.1.30/encryption/encryption";

const noun = [
    "waterfall",
    "river",
    "breeze",
    "moon",
    "rain",
    "wind",
    "sea",
    "morning",
    "snow",
    "lake",
    "sunset",
    "pine",
    "shadow",
    "leaf",
    "dawn",
    "glitter",
    "forest",
    "hill",
    "cloud",
    "meadow",
    "sun",
    "glade",
    "bird",
    "brook",
    "butterfly",
    "bush",
    "dew",
    "dust",
    "field",
    "fire",
    "flower",
    "firefly",
    "feather",
    "grass",
    "haze",
    "mountain",
    "night",
    "pond",
    "darkness",
    "snowflake",
    "silence",
    "sound",
    "sky",
    "shape",
    "surf",
    "thunder",
    "violet",
    "water",
    "wildflower",
    "wave",
    "water",
    "resonance",
    "sun",
    "log",
    "dream",
    "cherry",
    "tree",
    "fog",
    "frost",
    "voice",
    "paper",
    "frog",
    "smoke",
    "star",
];
const adjectives = [
    "autumn",
    "hidden",
    "bitter",
    "misty",
    "silent",
    "empty",
    "dry",
    "dark",
    "summer",
    "icy",
    "delicate",
    "quiet",
    "white",
    "cool",
    "spring",
    "winter",
    "patient",
    "twilight",
    "dawn",
    "crimson",
    "wispy",
    "weathered",
    "blue",
    "billowing",
    "broken",
    "cold",
    "damp",
    "falling",
    "frosty",
    "green",
    "long",
    "late",
    "lingering",
    "bold",
    "little",
    "morning",
    "muddy",
    "old",
    "red",
    "rough",
    "still",
    "small",
    "sparkling",
    "thrumming",
    "shy",
    "wandering",
    "withered",
    "wild",
    "black",
    "young",
    "holy",
    "solitary",
    "fragrant",
    "aged",
    "snowy",
    "proud",
    "floral",
    "restless",
    "divine",
    "polished",
    "ancient",
    "purple",
    "lively",
    "nameless",
];

function friendlyString() {
    return `${adjectives[Math.floor(Math.random() * adjectives.length)]}-${noun[Math.floor(Math.random() * noun.length)]}`;
}

function requireEnv(name: string): string {
    const value = Deno.env.get(name);
    if (value === undefined || value === "") {
        console.error(`Missing ${name} in container environment (set in .env, recreate container).`);
        Deno.exit(1);
    }
    return value;
}

const URIBASE = "obsidian://setuplivesync?settings=";

async function main() {
    const uri_passphrase = Deno.env.get("URI_PASSPHRASE") ?? friendlyString();

    const conf = {
        couchDB_URI: requireEnv("SERVER_URL"),
        couchDB_USER: requireEnv("COUCHDB_USER"),
        couchDB_PASSWORD: requireEnv("COUCHDB_PASSWORD"),
        couchDB_DBNAME: requireEnv("COUCHDB_DATABASE"),
        syncOnStart: true,
        gcDelay: 0,
        periodicReplication: true,
        syncOnFileOpen: true,
        encrypt: true,
        passphrase: requireEnv("PASSPHRASE"),
        usePathObfuscation: true,
        batchSave: true,
        batch_size: 50,
        batches_limit: 50,
        useHistory: true,
        disableRequestURI: true,
        customChunkSize: 50,
        syncAfterMerge: false,
        concurrencyOfReadChunksOnline: 100,
        minimumIntervalOfReadChunksOnline: 100,
        handleFilenameCaseSensitive: false,
        doNotUseFixedRevisionForChunks: false,
        settingVersion: 10,
        notifyThresholdOfRemoteStorageSize: 800,
    };

    const encryptedConf = encodeURIComponent(
        await encrypt(JSON.stringify(conf), uri_passphrase, false),
    );
    const theURI = `${URIBASE}${encryptedConf}`;

    console.log("\nYour uri_passphrase of Setup-URI is: ", uri_passphrase);
    console.log("This passphrase is never shown again, so please note it in a safe place.");
    console.log("\nConfig embedded in Setup-URI:");
    console.log("\n", conf);
    console.log(theURI);
}

await main();
