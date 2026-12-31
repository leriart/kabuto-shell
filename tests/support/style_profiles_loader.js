// Carga theme/StyleProfiles.js en Node ignorando la directiva QML
// `.pragma library` (necesaria para que todos los archivos QML compartan el
// mismo registro de rices y overrides). Se evalúa con el mismo envoltorio
// CommonJS que usaría require().

"use strict";

const fs = require("node:fs");
const vm = require("node:vm");

module.exports = function loadStyleProfiles(modulePath) {
    const source = fs.readFileSync(modulePath, "utf8")
        .replace(/^\.pragma library[ \t]*\r?\n?/m, "");
    const mod = { exports: {} };
    const wrapper = vm.runInThisContext(
        "(function (module, exports, require) {" + source + "\n})",
        { filename: modulePath }
    );
    wrapper(mod, mod.exports, require);
    return mod.exports;
};
