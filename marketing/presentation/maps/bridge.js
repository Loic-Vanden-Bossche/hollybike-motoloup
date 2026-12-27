// Clock for the original WebView scripts. Run at native time until the map is ready,
// then step by the exact delta irrespective of the GPU speed and screenshot latency.
window.filmClock = (() => {
  const request = window.requestAnimationFrame.bind(window)
  const perf = performance.now.bind(performance)
  const date = Date.now.bind(Date)
  let clock = null, wall, frame = 0
  const queue = new Map()
  window.requestAnimationFrame = (cb) => {
    const id = ++frame
    queue.set(id, cb)
    if (clock == null) request((t) => {
      if (clock == null && queue.delete(id)) cb(t)
    })
    return id
  }
  window.cancelAnimationFrame = (id) => queue.delete(id)
  performance.now = () => clock ?? perf()
  Date.now = () => clock == null ? date() : Math.round(wall + clock)
  return {
    freeze() {
      if (clock != null) return
      clock = perf()
      wall = date() - clock
    },
    step(ms) {
      this.freeze()
      clock += ms
      for (const [id, cb] of [...queue]) if (queue.delete(id)) cb(clock)
    },
    speed: () => perf(),
  }
})()
