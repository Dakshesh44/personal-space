"""Deterministic, editable categories for locally collected activity."""

CATEGORIES = ["Study", "Entertainment", "Productivity", "Personal", "Finance", "Social", "Other"]

_STUDY = ("classroom.google.com", "moodle", "canvas", "coursera", "edx.org", "khanacademy", "nptel", "leetcode", "geeksforgeeks", "hackerrank", "w3schools", "udemy", "quizlet")
_ENTERTAINMENT = ("youtube.com", "youtu.be", "netflix.com", "primevideo.com", "hotstar.com", "disneyplus.com", "twitch.tv", "spotify.com", "crunchyroll.com")
_FINANCE = ("sbi.co.in", "onlinesbi.sbi", "hdfcbank.com", "icicibank.com", "axisbank.com", "kotak.com", "paytm.com", "phonepe.com")
_SOCIAL = ("instagram.com", "facebook.com", "x.com", "twitter.com", "reddit.com", "discord.com", "web.whatsapp.com")
_PRODUCTIVITY = ("github.com", "gitlab.com", "stackoverflow.com", "notion.so", "drive.google.com", "docs.google.com")

def _matches(value: str, rules: tuple[str, ...]) -> bool:
    return any(rule in value for rule in rules)

def classify_domain(domain: str, profile: str = "") -> str:
    value, label = domain.lower(), profile.lower()
    for rules, category in ((_STUDY, "Study"), (_ENTERTAINMENT, "Entertainment"), (_FINANCE, "Finance"), (_SOCIAL, "Social"), (_PRODUCTIVITY, "Productivity")):
        if _matches(value, rules):
            return category
    if any(word in label for word in ("college", "study", "school", "class")):
        return "Study"
    if "bank" in label or "finance" in label:
        return "Finance"
    if "entertain" in label or "media" in label:
        return "Entertainment"
    if any(word in label for word in ("personal", "default")):
        return "Personal"
    return "Other"

def classify_app(app: str, title: str = "", stored: str = "") -> str:
    value = f"{app} {title}".lower()
    old = stored.lower()
    if old in ("video", "entertainment") or any(x in value for x in ("youtube", "netflix", "prime video", "movie", "hill climb", "game")):
        return "Entertainment"
    if old == "study" or any(x in value for x in ("classroom", "moodle", "canvas", "leetcode", "geeksforgeeks", "course")):
        return "Study"
    if old == "engineering" or any(x in value for x in ("code.exe", "pycharm", "studio64", "terminal", "powershell")):
        return "Productivity"
    if "chatgpt" in value:
        return "Productivity"
    if old == "browsing" or any(x in value for x in ("chrome.exe", "msedge.exe", "brave.exe", "firefox.exe")):
        return "Personal"
    return "Personal" if old in ("other", "personal") else "Other"
