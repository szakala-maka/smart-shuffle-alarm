"""Apply the repository workflow explicitly required by the specification."""
import json
import subprocess
from github import session

gh, env = session()
payload = {
    "required_status_checks": {"strict": True, "contexts": [
        "Format, analyze and test", "android", "ios", "Native alarms API 26", "Native alarms API 36",
        "Native alarms API 37",
    ]},
    "enforce_admins": True,
    "required_pull_request_reviews": {"dismiss_stale_reviews": True,
        "require_code_owner_reviews": False, "required_approving_review_count": 0},
    "restrictions": None,
    "required_linear_history": True,
    "allow_force_pushes": False,
    "allow_deletions": False,
}
subprocess.run([gh, "api", "repos/szakala-maka/smart-shuffle-alarm/branches/main/protection",
                "--method", "PUT", "--input", "-", "--silent"],
               env=env, input=json.dumps(payload), text=True, check=True)
print("main protection applied: pull requests, required quality/platform/device checks, linear history.")
