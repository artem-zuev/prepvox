#!/usr/bin/env python3
import json
import statistics
import sys


def samples(interview):
    rows = []
    for turn in interview.get("turns", []):
        timings = turn.get("timings") or {}
        if turn.get("speaker") != "interviewer":
            continue
        voice, commit, audio = timings.get("lastVoiceAt"), timings.get("finalTextAt"), timings.get("firstAudioAt")
        if voice is None or audio is None:
            continue
        rows.append({
            "total": audio - voice,
            "silence": (commit - voice) if commit is not None else None,
            "reply": (audio - commit) if commit is not None else None,
        })
    return rows


def percentile(values, share):
    ordered = sorted(values)
    index = min(len(ordered) - 1, max(0, round(share * (len(ordered) - 1))))
    return ordered[index]


def summary(values):
    if not values:
        return "n/a"
    return f"p50 {percentile(values, 0.5):.2f} s, p95 {percentile(values, 0.95):.2f} s, max {max(values):.2f} s"


def report(interview):
    rows = samples(interview)
    lines = [f"Interviewer replies measured: {len(rows)}"]
    for key, title in (("total", "End of answer → first audio"), ("silence", "  waiting for silence"), ("reply", "  Claude + voice after commit")):
        values = [row[key] for row in rows if row[key] is not None]
        lines.append(f"{title}: {summary(values)}")
    return "\n".join(lines)


def self_test():
    interview = {"turns": [
        {"speaker": "interviewer", "timings": None},
        {"speaker": "candidate", "timings": {"lastVoiceAt": 10.0}},
        {"speaker": "interviewer", "timings": {"lastVoiceAt": 10.0, "finalTextAt": 13.0, "firstTokenAt": 11.5, "firstAudioAt": 13.4}},
        {"speaker": "interviewer", "timings": {"lastVoiceAt": 30.0, "finalTextAt": 31.0, "firstTokenAt": 31.8, "firstAudioAt": 32.5}},
    ]}
    rows = samples(interview)
    assert len(rows) == 2
    assert abs(rows[0]["total"] - 3.4) < 1e-9
    assert abs(rows[1]["reply"] - 1.5) < 1e-9
    assert percentile([1, 2, 3, 4, 5], 0.5) == 3
    assert "Interviewer replies measured: 2" in report(interview)
    assert summary([]) == "n/a"
    print("self-test passed")


if __name__ == "__main__":
    if len(sys.argv) == 2 and sys.argv[1] == "--self-test":
        self_test()
    elif len(sys.argv) == 2:
        with open(sys.argv[1], encoding="utf-8") as handle:
            print(report(json.load(handle)))
    else:
        print("usage: scripts/latency.py <interview.json> | --self-test")
        sys.exit(2)
