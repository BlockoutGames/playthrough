// The report's entry: page.luau inlines this bundle after the data blocks it reads.
import { render } from "preact";
import "./styles.css";
import { App } from "./app/App.tsx";
import { readModel } from "./data/load.ts";
import { setKinds, useRoute } from "./lib/route.ts";
import { applyTheme, followSystem } from "./lib/theme.ts";
import { kindsOf } from "./model/run.ts";

applyTheme();
followSystem();
const model = readModel();
const kinds = kindsOf(model);
setKinds(kinds);

function Root() {
	return <App model={model} kinds={kinds} r={useRoute()} />;
}

render(<Root />, document.getElementById("app")!);
