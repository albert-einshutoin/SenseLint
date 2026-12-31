// Local traineddata only. Known cell boundaries isolate recognition from layout detection.
const {createWorker, PSM} = require("tesseract.js");
const readline = require("node:readline");
async function read() {
    let worker, language;
    try {
        for await (const row of readline.createInterface({input:process.stdin})) {
            const [lang, pixels, data] = row.split(" ");
            if (language !== lang) {
                if (worker) await worker.terminate();
                language = lang;
                worker = await createWorker(lang === "ja-JP" ? "jpn" : "eng", 1,
                    {langPath:process.argv[2], gzip:false, cacheMethod:"none"});
                await worker.setParameters({tessedit_pageseg_mode:PSM.SINGLE_LINE});
            }
            const size = Number(pixels), w = size*11, h = size*5/2;
            const cells = [];
            for (let i=0; i<4; ++i) {
                const rectangle = {left:w*(i%2)+2, top:h*Math.floor(i/2)+2, width:w-4, height:h-4};
                const {data:result} = await worker.recognize(Buffer.from(data,"base64"), {rectangle});
                cells.push([result.text.trim(), result.confidence]);
            }
            console.log(JSON.stringify({lang, size, cells}));
        }
    } finally {
        if (worker) await worker.terminate();
    }
}
read().catch(error => {console.error(error); process.exitCode = 1;});
