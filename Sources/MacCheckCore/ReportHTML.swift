import Foundation

extension Report {
    public var html: String {
        let score = assessment.score.map { "<strong>\($0)</strong> / 100" } ?? "<strong class=\"none\">Not scored</strong>"
        let index = assessment.categories.map { item -> String in
            let count = item.issues > 0 ? "\(item.issues) to review" : item.status.title
            return "<a href=\"#\(item.area.id)\"><span>\(item.area.title.htmlEscaped)</span><small class=\"\(item.status.rawValue)\">\(count)</small></a>"
        }.joined()
        let sections = assessment.categories.map { section($0) }.joined()
        let sellerDetails = seller.summary.map { "<div><dt>\($0.0.htmlEscaped)</dt><dd>\($0.1.htmlEscaped)</dd></div>" }.joined()
        let disclaimer = resumed ? "<aside>\(Self.resumeWarning)</aside>" : ""
        let missing = selectedChecks.filter { !finishedChecks.contains($0) }.map(\.title)
        let excluded = Check.allCases.filter { !selectedChecks.contains($0) }.map(\.title)
        let notes = methodology.map { "<p>\($0.htmlEscaped)</p>" }.joined()
        let model = configuration.htmlEscaped
        return """
        <!doctype html>
        <html lang="en"><head>
        <meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; object-src 'none'">
        <meta name="viewport" content="width=device-width,initial-scale=1">
        <meta name="referrer" content="no-referrer">
        <meta name="color-scheme" content="light dark">
        <title>MacCheck · \(model)</title>
        <style>\(Self.reportStyle)</style></head>
        <body id="top">
        <div class="sheet">
          <header>
            <div class="masthead">
              <svg width="38" height="38" viewBox="0 0 40 40" fill="none" aria-hidden="true">
                <rect width="40" height="40" rx="12" fill="#086c62"/>
                <g stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">
                <path d="M9 25V12q0-2 2-2h18q2 0 2 2v13M6 29h28M15 19l4 4 7-8"/></g>
              </svg>MacCheck
            </div>
            <div class="meta">Inspection record &nbsp; / &nbsp; v\(appVersion)<br>\(timestamp)</div>
          </header>
          \(disclaimer)
          <div class="intro">
            <div>
              <div class="kicker">\(mode.title) &nbsp; · &nbsp; \(phase.title)</div>
              <h1>\(assessment.decision.htmlEscaped)</h1>
              <p class="configuration">\(model)</p>
              <p>\(assessment.guidance.htmlEscaped)</p>
            </div>
            <div class="rating">
              <div class="kicker">Condition</div>
              <div class="score">\(score)</div>
              <p>\(assessment.scoreReason.htmlEscaped)</p>
            </div>
          </div>
          <div class="rule"><b>\(seller.asking.htmlEscaped)</b>
          <span>\(finishedChecks.count) of \(selectedChecks.count) checks finished</span><span>\(pending.count) manual checks open</span>
          <span>\(privacyLabel.htmlEscaped)</span></div>
          <div class="layout">
            <nav aria-label="Contents">
              <a href="#review">Before paying</a>
              <a href="#seller">Seller claims</a>
              \(index)
              <a href="#methods">Method &amp; limits</a>
            </nav>
            <main>
              <section id="review"><h2>Before paying</h2>
                \(list("Critical findings", assessment.critical, accent: "failed"))
                \(list("Security checks to review", assessment.securityReview, accent: "warning"))
                \(list("Required ownership checks", assessment.outstandingOwnership, accent: "warning"))
                \(list("Repairs and claims to review", assessment.leverage, accent: "warning"))
                <p>\(Assessment.limits.htmlEscaped)</p>
                \(list("Unfinished tests", missing, accent: "inconclusive"))
                \(list("Not selected", excluded, accent: "info"))
                \(assessment.missingEvidence.isEmpty ? "" : "<details><summary>Evidence still needed for scoring (\(assessment.missingEvidence.count))</summary>\(list("Additional checks", assessment.missingEvidence, accent: "info"))</details>")
              </section>
              <section id="seller"><h2>Seller claims</h2>
                <p>Buyer-entered details. Verify against the listing, receipt and hardware.</p>
                <dl>\(sellerDetails)</dl>
              </section>
              \(sections)
              <section id="methods"><h2>Method &amp; limits</h2>
                <p>MacCheck \(appVersion) · Benchmarks \(benchmarkVersion) · Reference database \(referenceRevision)</p>
                <p>Exported \(ISO8601DateFormatter().string(from: exportedAt)). \(privacyLabel.htmlEscaped).</p>
                \(notes)
                <p>Review the files before sharing. For an independent valuation, give a web-enabled assistant the redacted report.json and ai-analysis-prompt.md. Never send a private copy.</p>
              </section>
            </main>
          </div>
          <footer><b>MacCheck</b><span>Saved locally &nbsp; · &nbsp; Review before sharing</span><a href="#top">Back to top ↑</a></footer>
        </div></body></html>
        """
    }

    private func list(_ heading: String, _ values: [String], accent: String) -> String {
        guard !values.isEmpty else { return "" }
        return "<h3 class=\"\(accent)\">\(heading)</h3><ul>" + values.map { "<li>\($0.htmlEscaped)</li>" }.joined() + "</ul>"
    }

    private func section(_ assessment: AreaAssessment) -> String {
        let rows = findings.filter { $0.area == assessment.area }
        let ordered = rows.filter { $0.status.needsReview } + rows.filter { !$0.status.needsReview }
        let body = ordered.map { row in
            let note = note(for: row)
            let userNote = note.isEmpty ? "" : "<p class=\"note\">Buyer note · \(note.htmlEscaped)</p>"
            let detail = row.detail.isEmpty ? "" : "<p>\(row.detail.htmlEscaped)</p>"
            let source = row.source.isEmpty ? "" : row.source.htmlEscaped + " · "
            let critical = row.critical ? "Stop · " : ""
            return """
            <article>
              <div class="row"><b>\(row.title.htmlEscaped)</b><span class="state \(row.status.rawValue)">\(critical)\(row.status.title)</span></div>
              <div class="value">\(row.value.htmlEscaped)</div>
              \(sparkline(row.samples))
              \(detail)\(userNote)
              <small>\(source)\(row.confidence.rawValue) confidence</small>
            </article>
            """
        }.joined()
        return """
        <section id="\(assessment.area.id)">
          <div class="row"><h2>\(assessment.area.title.htmlEscaped)</h2><span class="state \(assessment.status.rawValue)">\(assessment.status.title)</span></div>
          <small>\(assessment.observations) observations · \(assessment.unverified) open or unavailable</small>
          \(rows.isEmpty ? "<p>No check recorded for this area.</p>" : body)
          <a class="jump" href="#top">Back to top ↑</a>
        </section>
        """
    }

    private func sparkline(_ values: [Double]) -> String {
        guard values.count >= 2, let low = values.min(), let high = values.max() else { return "" }
        let width = 520
        let step = max(1, values.count / width)
        let path = stride(from: 0, to: values.count, by: step).map { i -> String in
            let x = Double(i) / Double(values.count - 1) * Double(width)
            let y = high == low ? 26 : 47 - 42 * ((values[i] - low) / (high - low))
            return "\(Int(x)),\(Int(y))"
        }.joined(separator: " ")
        let description = "\(values.count) readings · low \(BenchFormat.number(low, 2)) · high \(BenchFormat.number(high, 2))"
        return """
        <figure><svg viewBox="0 0 520 52" preserveAspectRatio="none" aria-hidden="true">
        <path d="M0 26h520" stroke="currentColor" opacity=".22" stroke-dasharray="3 4"/>
        <polyline points="\(path)" vector-effect="non-scaling-stroke" fill="none" stroke="currentColor" stroke-width="2"/>
        </svg><figcaption>\(description)</figcaption></figure>
        <details><summary>All readings in order</summary><p>\(values.map { String($0) }.joined(separator: ", "))</p></details>
        """
    }

    private static let reportStyle = """
    :root{--ink:#142c2b;--muted:#4f6363;--paper:#fdfefc;--border:#d9e2df;--tint:#edf6f2;--accent:#09645b;--amber:#905308;--red:#a22c31}
    @media(prefers-color-scheme:dark){:root{--ink:#edf5f2;--muted:#b0bfbc;--paper:#101a1a;--border:#32403f;--tint:#192d2a;--accent:#80dec4;--amber:#f6c685;--red:#ff9c98}}
    *{box-sizing:border-box}html{scroll-padding:2rem}body{font:16px/1.5 -apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;margin:0;background:var(--paper);color:var(--ink);overflow-wrap:anywhere}
    .sheet{max-width:1240px;margin:auto;padding:0 clamp(20px,5vw,72px)}header,footer,.masthead,.row,.rule{display:flex;align-items:center;justify-content:space-between;gap:14px}
    header,footer{padding:32px 0;border-bottom:1px solid var(--border)}.masthead{font-weight:700;font-size:24px;letter-spacing:-.75px;gap:10px}
    .meta{text-align:right}.meta,.kicker,small,figcaption,.rule,.jump,footer{font-size:13px;color:var(--muted)}
    .kicker{letter-spacing:1.8px;text-transform:uppercase;font-weight:700;color:var(--accent);font-size:11px}
    .intro{display:grid;grid-template-columns:minmax(0,1fr) 248px;gap:7%;margin:44px 0;align-items:center}
    h1,h2{font-weight:550;line-height:1.08;letter-spacing:-.035em;margin:0}
    h1{font-family:ui-serif,Georgia,serif;font-size:clamp(40px,5.6vw,72px);font-weight:500;margin:12px 0 18px;max-width:16em;text-wrap:balance}
    h2{font-size:28px}h3{font-size:17px;margin:24px 0 4px}p,ul{margin:9px 0;color:var(--muted)}ul{padding-left:1.4em}li{margin:6px 0}
    .configuration{font-weight:650;color:var(--ink)}.rating,aside{background:var(--tint);padding:22px;border-radius:16px}
    aside{margin-top:15px;color:var(--amber)}.rating p{font-size:14px;margin-bottom:0}.score{color:var(--accent);margin:8px 0}.score strong{font-size:52px;line-height:1.2;letter-spacing:-.05em}.score .none{font-size:28px;letter-spacing:-.02em}
    .rule{border-block:1px solid var(--border);padding:15px 0;flex-wrap:wrap;gap:10px 20px}.rule b{color:var(--ink)}
    .layout{display:grid;grid-template-columns:242px minmax(0,1fr);gap:7%;align-items:start;margin:40px 0}
    nav{position:sticky;top:18px;max-height:94vh;overflow:auto}a{color:var(--accent);text-decoration:none}a:hover{text-decoration:underline}a:focus-visible,summary:focus-visible{outline:2px solid var(--accent)}
    nav a{font-size:14px;line-height:1.28;display:flex;justify-content:space-between;gap:14px;color:var(--ink);padding:12px 0;border-bottom:1px solid var(--border);align-items:center}
    nav a small{text-align:right;font-size:12px;max-width:90px}.state{font-size:13px;font-weight:600;flex:none;color:var(--muted)}.passed,.manual,.info{color:var(--accent)}
    .warning{color:var(--amber)}.failed{color:var(--red)}.row{align-items:baseline;flex-wrap:wrap;gap:5px 12px}
    section{border-top:2px solid var(--ink);padding:22px 0 48px}section>small{display:block;margin:6px 0 22px}
    article{padding:18px 0;border-top:1px solid var(--border);break-inside:avoid}article p,details,summary{font-size:14px}
    article b{font-weight:550}article .value{font-size:20px;font-weight:500;letter-spacing:-.02em;margin-top:2px;font-variant-numeric:tabular-nums}
    article .note{padding-left:14px;border-left:2px solid var(--accent)}article small{font-size:12px}
    figure{margin:16px 0;color:var(--accent)}figure svg{width:100%;height:56px;display:block}figcaption{margin-top:6px}
    summary{cursor:pointer;color:var(--accent)}dl{display:grid;grid-template-columns:1fr 1fr;gap:15px 32px}
    dl div{border-top:1px solid var(--border);padding-top:10px}dt{font-size:13px;color:var(--muted)}dd{font-weight:550;margin:0}
    footer{border-top:1px solid var(--border);flex-wrap:wrap}
    @media(max-width:850px){.layout{display:block}nav{display:none}.intro{gap:28px;grid-template-columns:1fr}.rating{padding:18px}.sheet{max-width:740px}}
    @media(max-width:510px){header{align-items:start;flex-direction:column}.meta{text-align:left}dl{grid-template-columns:1fr}footer{display:block}.rule{display:grid}}
    @media print{*{color:#111!important;background:#fff!important}body{font-size:10pt}.sheet{padding:0}nav,.jump,details{display:none}.layout{display:block}section{padding-bottom:18px}h1{font-size:34pt}h2,h3,.row{break-after:avoid}header,footer,article{padding:8px 0}.intro{margin:20px 0}}
    """
}
