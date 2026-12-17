import Link from "next/link";
import { SiteHeader } from "@/components/classroom/brand";

const sampleAnswers = [
  { label: "Break it into smaller steps", votes: 14, percent: 50, color: "indigo" },
  { label: "Talk it through together", votes: 8, percent: 29, color: "blue" },
  { label: "Try a different approach", votes: 4, percent: 14, color: "violet" },
  { label: "Take a moment to reflect", votes: 2, percent: 7, color: "gray" },
];

/** An explicitly labeled illustration, never presented as a connected session. */
function SessionIllustration() {
  return (
    <figure className="session-illustration" aria-labelledby="example-heading">
      <div className="illustration-top"><span className="tiny-brand">CLASSROOM LIVE</span><span className="example-tag">Example session</span></div>
      <div className="question-top"><span className="question-badge">Question 1 of 3</span><span className="sample-code">JOIN CODE <strong>ABC234</strong></span></div>
      <h2 id="example-heading">What helps you solve<br className="desktop-break" /> a challenging problem?</h2>
      <div className="response-heading"><span>Class responses</span><span>28 responses</span></div>
      <ul className="sample-results" aria-label="Illustrative answer totals">
        {sampleAnswers.map((answer, index) => (
          <li key={answer.label}>
            <div className="answer-label"><span><b aria-hidden="true">{String.fromCharCode(65 + index)}</b>{answer.label}</span><strong>{answer.votes}<span className="sr-only"> votes</span></strong></div>
            <div className="bar-track" aria-hidden="true"><div className={`bar-fill bar-${answer.color}`} style={{ width: `${answer.percent}%` }} /></div>
          </li>
        ))}
      </ul>
      <figcaption><span className="caption-symbol" aria-hidden="true">✓</span> A little insight. A better conversation.<span className="sample-label">Illustrative results</span></figcaption>
    </figure>
  );
}

export default function HomePage() {
  return (
    <>
      <SiteHeader />
      <main id="main-content">
        <section className="hero" aria-labelledby="hero-heading">
          <div className="hero-copy">
            <p className="eyebrow"><span aria-hidden="true" /> MORE PARTICIPATION. MORE POSSIBILITY.</p>
            <h1 id="hero-heading">Every voice.<br /><span>In the room.</span></h1>
            <p className="hero-description">Turn a question into a conversation. Bring your classroom together with simple polls, shared curiosity, and insights as they happen.</p>
            <div className="hero-actions"><Link className="button" href="/login">I’m hosting</Link><Link className="button button-secondary" href="/join">I’m a student</Link></div>
            <p className="hero-note"><span aria-hidden="true">✓</span> A nickname. A code. A seat in the conversation.</p>
          </div>
          <div className="hero-visual"><div className="visual-grid" aria-hidden="true" /><SessionIllustration /><div className="visual-note"><span aria-hidden="true">✦</span> Small questions. Big understanding.</div></div>
        </section>

        <section className="entry-section" aria-labelledby="entry-heading">
          <div className="section-heading"><p className="eyebrow">A PLACE FOR EVERYONE</p><h2 id="entry-heading">One classroom. Two ways in.</h2><p>Choose your side of the conversation.</p></div>
          <div className="entry-grid">
            <article className="entry-card"><span className="entry-icon" aria-hidden="true">▥</span><div><p className="card-kicker">FOR TEACHERS</p><h3>Make room for discovery.</h3><p>Create a quiz, guide the discussion, and see what your classroom is thinking.</p><Link className="text-link" href="/login">Open the host space</Link></div></article>
            <article className="entry-card"><span className="entry-icon student-icon" aria-hidden="true">✳</span><div><p className="card-kicker">FOR STUDENTS</p><h3>Your perspective belongs here.</h3><p>Bring your nickname and your session code. Share your answer, one question at a time.</p><Link className="text-link" href="/join">Find your session</Link></div></article>
          </div>
        </section>

        <section className="how-section" id="how-it-works" aria-labelledby="how-heading">
          <div className="section-heading"><p className="eyebrow">LESS SETUP. MORE CONNECTION.</p><h2 id="how-heading">From question to conversation.</h2></div>
          <ol className="steps"><li><span className="step-marker" aria-hidden="true">01</span><h3>Ask something good.</h3><p>Build a multiple-choice quiz around what you want your class to explore.</p></li><li><span className="step-marker" aria-hidden="true">02</span><h3>Bring everyone in.</h3><p>Share a six-character code. Students join with a nickname, without signing up.</p></li><li><span className="step-marker" aria-hidden="true">03</span><h3>See the bigger picture.</h3><p>Follow the responses together and use the insights to guide what comes next.</p></li></ol>
        </section>
      </main>
      <footer className="site-footer"><span>Classroom Live</span><p>Built for curious minds. Designed for every voice.</p><span className="footer-project">A project by Miguel Hernandez</span></footer>
    </>
  );
}
