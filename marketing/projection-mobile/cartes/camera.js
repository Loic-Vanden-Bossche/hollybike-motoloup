// Les aides caméra sont insérées par browser.py depuis le studio de présentation.
async function projection(page, action, { capture, still, loop }) {
  const origin = "http://127.0.0.1:18761";
  if (!page.url().startsWith(origin + "/")) throw Error("Onglet incorrect");
  if (action === "setup") {
    await page.route("**/*", (route) =>
      route.request().url().startsWith(origin + "/")
        ? route.continue()
        : route.abort(),
    );
    return;
  }
  async function open(name, width, height, ratio, options = {}) {
    await page.setViewportSize({ width, height });
    await page.goto(origin + "/" + name + ".html");
    await page.evaluate(async ({ name, ratio, options }) => {
      Object.defineProperty(window, "devicePixelRatio", { value: ratio });
      await studio.setup(name, { day: true, ...options });
    }, { name, ratio, options });
    await page.waitForFunction(() => {
      const current = studio.state();
      return current.active && current.loaded && !current.failed && !current.working;
    }, undefined, { timeout: 40000 });
  }

  if (action === "groupe") {
    await open("live", 1024, 580, 1.1);
    await page.evaluate(() => {
      studio.sendCrew(0);
      document.getElementById("crew").click();
    });
    await page.waitForTimeout(1700);
    await page.waitForFunction(() => studio.state().active && studio.state().loaded);
    await page.evaluate(() => {
      studio.sendCrew(0);
      filmClock.freeze();
    });
    return capture(page, "groupe", 0, 5, 200, 200, 1.25);
  }

  if (action === "solo") {
    await open("live", 794, 476, 1.3, { free: 28670, speed: 9 });
    return still(page, "suite-libre-roule", 1.62);
  }

  if (action === "guide") {
    await open("guide", 414, 798, 1.3);
    await page.waitForFunction(() => studio.state().ready);
    await page.waitForTimeout(350);
    await page.evaluate(() => filmClock.freeze());
    return capture(page, "guide", 0, 6, 500 / 3, 500 / 3, 1.5);
  }

  if (action === "weather") {
    await open("weather", 928, 636, 1.3);
    await still(page, "weather-start", 1.5);
    await page.evaluate(() => {
      filmClock.freeze();
      document.getElementById("play").click();
    });
    return capture(page, "weather", 0, 6, 210, 0, 1.4);
  }

  if (action === "fuel") {
    await open("fuel", 980, 682, 1.3);
    await still(page, "fuel-near", 1.5);
    await page.evaluate(() => document.getElementById("along").click());
    await page.waitForTimeout(3300);
    await still(page, "fuel-route", 1.5);
    await page.evaluate(() => document.querySelector("#items").firstElementChild.click());
    await page.waitForTimeout(1700);
    return still(page, "fuel-stop", 1.5);
  }

  if (action === "roadbook") {
    await open("roadbook", 1036, 706, 1.3);
    await page.waitForTimeout(1000);
    await still(page, "book-result", 1.45);
    await page.evaluate(() => document.getElementById("order").click());
    return still(page, "book-stages", 1.45);
  }

  if (action === "boucle") {
    await page.setViewportSize({ width: 988, height: 876 });
    const locale = await page.context().newCDPSession(page);
    await locale.send("Emulation.setLocaleOverride", { locale: "fr-FR" });
    await page.goto(origin + "/roadbook.html");
    const legs = await page.evaluate(async () => (await fetch("/loop.json")).json());
    await page.evaluate(loop, legs);
    await page.waitForFunction(() => map.areTilesLoaded() && document.querySelector(".inspire"));
    await page.evaluate(() => {
      document.querySelector(".inspire").click();
      document.querySelectorAll("#form input,#form select").forEach((el, i) => {
        if (i > 1 && i < 6) {
          el.value = [300, 155, 45, 15][i - 2];
          el.dispatchEvent(new Event("change", { bubbles: true }));
        }
      });
    });
    await still(page, "loop-form", 1.5);
    await page.setViewportSize({ width: 988, height: 756 });
    await page.evaluate(() => document.querySelector("#form").requestSubmit());
    await page.waitForFunction(() => document.querySelector("#form .copper")?.innerText.includes("roadbook"));
    await page.evaluate(() => document.querySelector("#form .copper").click());
    await page.waitForTimeout(1200);
    const result = await still(page, "loop-ready", 1.5);
    await locale.detach();
    return result;
  }

  if (action === "radar") {
    await page.setViewportSize({ width: 786, height: 624 });
    await page.goto(origin + "/radar.html");
    await page.evaluate(async () => {
      Object.defineProperty(window, "devicePixelRatio", { value: 1.3 });
      const { weather } = await (await fetch("/studio.json")).json();
      // rain.js intercepte le manifeste et les tuiles dans la page, sans accès réseau.
      const observations = await fetch("https://api.rainviewer.com/public/weather-maps.json");
      window.rainFrames = (await observations.json()).radar.past;
      window.sequence = [];
      openRadar({
        day: true,
        reduced: true,
        lines: weather.lines,
        focus: weather.lines[0][0],
        focusLabel: "Le Bourg-d’Oisans",
        onStatus: (type, time) => sequence.push({ type, time }),
      });
    });
    await page.waitForFunction(() => radarMap?.areTilesLoaded() && !!radarOverlay);
    return page.evaluate(() => [sequence, rainFrames.length]);
  }

  if (action === "pluie") {
    const c = await page.context().newCDPSession(page);
    for (let i = 0; i < 13; i++) {
      await page.evaluate((i) => {
        const f = rainFrames[i];
        radarFrame(f.time, 0.78, f.path);
      }, i);
      await page.waitForFunction((i) =>
        sequence.find((m) => m.time === rainFrames[i].time && m.type === "loaded")
        && !radarFailed && radarMap.areTilesLoaded(), i, { timeout: 20000 });
      await page.waitForTimeout(250);
      const { data } = await c.send("Page.captureScreenshot", {
        format: "jpeg", quality: 98, optimizeForSpeed: true,
        clip: { x: 0, y: 0, width: 786, height: 624, scale: 1.5 },
        captureBeyondViewport: false,
      });
      const target = origin + "/radar/" + String(i).padStart(4, "0") + ".jpg";
      const result = await page.request.post(target, {
        data: Buffer.from(data, "base64"), headers: { Origin: origin },
      });
      if (!result.ok()) throw Error("Échec du radar " + i);
      await result.dispose();
    }
    await c.detach();
    return page.evaluate(() => [sequence, radarFailed]);
  }
}
