#!/usr/bin/env python3
"""Framework-agnostic backend architecture and API endpoint discovery utility."""

import argparse
import json
import os
import re
from pathlib import Path

SKIP_DIRS = {
    ".git", "node_modules", "__pycache__", ".venv", "venv", "env",
    "build", "dist", ".dart_tool", ".gradle", "android", "ios",
    "macos", "linux", "windows", "Vulnerability Test Results",
}


def detect_stack(repo_root: Path) -> dict:
    manifests = {}
    for rel in [
        "backend/requirements.txt", "requirements.txt", "pyproject.toml", "Pipfile",
        "package.json", "backend/package.json", "pom.xml", "build.gradle",
        "go.mod", "composer.json", "Gemfile",
    ]:
        p = repo_root / rel
        if p.is_file():
            manifests[rel] = p.read_text(encoding="utf-8", errors="ignore")

    frameworks = []
    languages = set()
    databases = set()
    upload_features = False
    auth_mechanisms = set()
    docs_files = []

    all_text = "\n".join(manifests.values()).lower()
    if any(k.endswith(("requirements.txt", "pyproject.toml", "Pipfile")) for k in manifests):
        languages.add("Python")
        if "flask" in all_text:
            frameworks.append("Flask")
        if "fastapi" in all_text:
            frameworks.append("FastAPI")
        if "django" in all_text:
            frameworks.append("Django")
        if "mysql" in all_text:
            databases.add("MySQL")
        if "psycopg" in all_text or "postgres" in all_text:
            databases.add("PostgreSQL")
        if "pymongo" in all_text:
            databases.add("MongoDB")
        if "sqlalchemy" in all_text:
            frameworks.append("SQLAlchemy ORM")
    if any(k.endswith("package.json") for k in manifests):
        languages.add("JavaScript/TypeScript")
        if "@nestjs/core" in all_text:
            frameworks.append("NestJS")
        if '"express"' in all_text:
            frameworks.append("Express")
    if "pom.xml" in manifests or "build.gradle" in manifests:
        languages.add("Java")
        if "spring" in all_text:
            frameworks.append("Spring Boot")
    if "go.mod" in manifests:
        languages.add("Go")
        if "gin-gonic" in all_text:
            frameworks.append("Gin")
    if "composer.json" in manifests:
        languages.add("PHP")
        if "laravel" in all_text:
            frameworks.append("Laravel")
    if "Gemfile" in manifests:
        languages.add("Ruby")
        if "rails" in all_text:
            frameworks.append("Ruby on Rails")

    source_files = []
    for root, dirs, files in os.walk(repo_root):
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
        for f in files:
            p = Path(root) / f
            rel = p.relative_to(repo_root).as_posix()
            if f.lower() in ("swagger.json", "openapi.json", "openapi.yaml", "openapi.yml", "schema.graphql"):
                docs_files.append(rel)
            if p.suffix.lower() in (".py", ".js", ".ts", ".java", ".go", ".php", ".rb", ".cs"):
                if rel.startswith(("website/", "website_html_backup/", "src/", "scripts/")):
                    continue
                source_files.append(p)

    orm_usage = "None detected (raw SQL)"
    cors_detected = False
    for sf in source_files:
        txt = sf.read_text(encoding="utf-8", errors="ignore")
        if "request.files" in txt or "multer" in txt or "MultipartFile" in txt or "UploadFile" in txt:
            upload_features = True
        if "CORS(" in txt or "flask_cors" in txt or "cors(" in txt:
            cors_detected = True
        if "hmac." in txt or "jwt" in txt.lower():
            auth_mechanisms.add("Signed HMAC/JWT Bearer & HttpOnly Cookie")
        if "set_cookie" in txt:
            auth_mechanisms.add("Server-issued Session Cookie")
        if "SQLAlchemy" in txt or "models.Model" in txt or "TypeORM" in txt or "PrismaClient" in txt:
            orm_usage = "ORM detected"
        if "mysql.connector" in txt and "cursor.execute" in txt:
            databases.add("MySQL (mysql-connector-python)")

    return {
        "languages": sorted(languages) or ["Unknown"],
        "frameworks": frameworks or ["Generic REST API"],
        "databases": sorted(databases) or ["Unknown"],
        "orm_usage": orm_usage,
        "api_architecture": "REST JSON API",
        "authentication_mechanisms": sorted(auth_mechanisms) or ["Custom / Unknown"],
        "middleware": ["Flask-CORS" if cors_detected else "Framework default"],
        "file_uploads": upload_features,
        "api_docs": docs_files or ["None (no OpenAPI/Swagger specification found)"],
        "manifests": sorted(manifests.keys()),
    }


def _infer_flask_auth(decorators: list[str], body_snippet: str) -> tuple[str, str]:
    joined = " ".join(decorators)
    if "@require_admin" in joined:
        return "Yes", "ADMIN, SUPER_ADMIN"
    if "@require_driver_vehicle" in joined:
        return "Yes", "DRIVER (vehicle owner), ADMIN, SUPER_ADMIN"
    if "@require_authenticated" in joined:
        return "Yes", "DRIVER, ADMIN, SUPER_ADMIN"
    if "verify_admin_token" in body_snippet and "verify_auth_token" in body_snippet:
        return "Conditional (Token or Admin)", "QR_PASS (single-use) or ADMIN/SUPER_ADMIN"
    if "verify_auth_token" in body_snippet:
        return "Conditional", "Authenticated / Token-verified"
    if "X-Payment-Signature" in body_snippet:
        return "Webhook HMAC", "Payment Provider (signed payload)"
    if "analyze_route" in body_snippet:
        return "Conditional (when vehicleNo supplied)", "Public (anonymous route lookup) / Owner+Admin (with vehicleNo)"
    if "def request_password_reset" in body_snippet:
        return "No (Disabled 501)", "Public (returns 501 unavailable)"
    return "No", "Public"


def discover_endpoints(repo_root: Path) -> list[dict]:
    endpoints = []
    seen = set()

    for root, dirs, files in os.walk(repo_root):
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
        for fname in files:
            fpath = Path(root) / fname
            rel = fpath.relative_to(repo_root).as_posix()
            if rel.startswith(("website/", "website_html_backup/", "src/", "scripts/security/")):
                continue
            if fpath.suffix.lower() not in (".py", ".js", ".ts", ".java", ".go", ".php"):
                continue

            lines = fpath.read_text(encoding="utf-8", errors="ignore").splitlines()
            for idx, line in enumerate(lines):
                # Flask / Python routes
                m_flask = re.search(
                    r'@(?:\w+)\.route\(\s*[\'"]([^\'"]+)[\'"](?:.*?methods\s*=\s*\[([^\]]+)\])?',
                    line,
                )
                if m_flask:
                    route_path = m_flask.group(1)
                    methods_raw = m_flask.group(2) or "'GET'"
                    methods = ", ".join(
                        m.strip().strip("'\"").upper() for m in methods_raw.split(",") if m.strip()
                    )
                    decs = [line.strip()]
                    j = idx + 1
                    while j < len(lines) and lines[j].strip().startswith("@"):
                        decs.append(lines[j].strip())
                        j += 1
                    body_snippet = "\n".join(lines[idx : min(len(lines), idx + 35)])
                    auth_req, roles = _infer_flask_auth(decs, body_snippet)
                    key = (route_path, methods, rel)
                    if key not in seen:
                        seen.add(key)
                        endpoints.append({
                            "endpoint": route_path,
                            "method": methods,
                            "auth_required": auth_req,
                            "expected_roles": roles,
                            "controller": f"{rel}:{idx + 1}",
                        })
                    continue

                # FastAPI routes
                m_fast = re.search(
                    r'@(?:\w+)\.(get|post|put|patch|delete)\(\s*[\'"]([^\'"]+)[\'"]',
                    line,
                    re.IGNORECASE,
                )
                if m_fast and fpath.suffix.lower() == ".py":
                    method = m_fast.group(1).upper()
                    route_path = m_fast.group(2)
                    body_snippet = "\n".join(lines[idx : min(len(lines), idx + 20)])
                    auth_req = "Yes" if "Depends(" in body_snippet else "Unknown"
                    key = (route_path, method, rel)
                    if key not in seen:
                        seen.add(key)
                        endpoints.append({
                            "endpoint": route_path,
                            "method": method,
                            "auth_required": auth_req,
                            "expected_roles": "Depends-scoped" if auth_req == "Yes" else "Public/Unspecified",
                            "controller": f"{rel}:{idx + 1}",
                        })
                    continue

                # Express / JS / TS routes
                m_exp = re.search(
                    r'\b(?:app|router)\.(get|post|put|patch|delete)\(\s*[\'"]([^\'"]+)[\'"]',
                    line,
                )
                if m_exp and fpath.suffix.lower() in (".js", ".ts"):
                    method = m_exp.group(1).upper()
                    route_path = m_exp.group(2)
                    key = (route_path, method, rel)
                    if key not in seen:
                        seen.add(key)
                        endpoints.append({
                            "endpoint": route_path,
                            "method": method,
                            "auth_required": "Middleware-dependent",
                            "expected_roles": "Inspect route middleware",
                            "controller": f"{rel}:{idx + 1}",
                        })

    return endpoints


def main():
    parser = argparse.ArgumentParser(description="Discover backend architecture and API routes.")
    parser.add_argument("--repo", default=".", help="Path to repository root")
    parser.add_argument("--out", default="", help="Optional path to write JSON output")
    args = parser.parse_args()

    repo_root = Path(args.repo).resolve()
    result = {
        "inventory": detect_stack(repo_root),
        "endpoints": discover_endpoints(repo_root),
    }
    payload = json.dumps(result, indent=2)
    if args.out:
        out_path = Path(args.out)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(payload, encoding="utf-8")
    else:
        print(payload)


if __name__ == "__main__":
    main()
