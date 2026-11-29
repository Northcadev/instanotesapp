#!/usr/bin/env python3
"""Writes demo data in the app's storage format, for simulator screenshots.

Usage: seed.py <container_dir> <store|inbox>
"""
import json
import os
import shutil
import sys
import time
import uuid

root = sys.argv[1]
mode = sys.argv[2]
here = os.path.dirname(os.path.abspath(__file__))
now = time.time() - 978307200  # Foundation's reference date (2001-01-01)
DAY = 86400


def u():
    return str(uuid.uuid4()).upper()


def note(text, x, y, color="yellow", link=None, age=0):
    return {
        "id": u(), "text": text, "x": x, "y": y, "color": color,
        "link": link or {"core": {}}, "createdAt": now - age,
    }


def board(title, updated, source=None, notes=None, folder=None, pinned=False):
    return {
        "id": u(), "title": title, "createdAt": updated - 60, "updatedAt": updated,
        "folderID": folder, "isPinned": pinned, "source": source, "notes": notes or [],
    }


def source(kind, code, author, caption, image, aspect):
    path = "p" if kind == "post" else "reel"
    return {
        "url": f"https://www.instagram.com/{path}/{code}/", "kind": kind, "shortcode": code,
        "author": author, "caption": caption, "thumbnailFile": image, "aspectRatio": aspect,
        "lastFetchAttempt": now,
    }


images = os.path.join(root, "Images")
os.makedirs(images, exist_ok=True)
for name in ["pinned.jpg", "ski.jpg", "golden.jpg"]:
    shutil.copy(os.path.join(here, name), os.path.join(images, name))

folder_id = u()

if mode == "store":
    boards = [
        board("Golden hour b-roll shots", now - 3 * DAY,
              source("reel", "DEMO002", "lightchaser.films", "5 golden hour shots to steal", "golden.jpg", 0.5625),
              [note("Silhouette on the ridge, 50mm", 0, -300)], pinned=True),
        board("Ski edit transitions that hit", now - 600,
              source("reel", "DEMO001", "powderframes", "Ski edit transitions that actually hit", "ski.jpg", 0.5625),
              [note("Whip pan → match on the next turn", -105, 270)]),
        board("Hooks for client reels", now - 1.2 * DAY, None,
              [note("Start with the result, then rewind", 0, 260)], folder=folder_id),
        board("Brand colour ideas", now - 9 * DAY, None, []),
    ]
    store = {"version": 1, "folders": [{"id": folder_id, "name": "Personal Brand", "createdAt": now - 20 * DAY}],
             "boards": boards}
    with open(os.path.join(root, "store.json"), "w") as fh:
        json.dump(store, fh)
    print("wrote store.json")
else:
    pin1 = note("Pin 1: Who I am + what I film", -105, -265, "yellow", age=400)
    pin2 = note("Pin 2: Proof. My best client edit", 105, -265, "pink", age=300)
    pin3 = note("Pin 3: How to book me (DM 'FILM')", -105, 265, "blue", age=200)
    branch = note("Hook idea: start with the final shot", 105, 265, "green", {"note": {"_0": pin3["id"]}}, age=100)
    b = board("3 pinned posts your profile needs", now,
              source("post", "DEMO003", "creator.playbook", "3 pinned posts every personal brand needs", "pinned.jpg", 0.8),
              [pin1, pin2, pin3, branch])
    os.makedirs(os.path.join(root, "Inbox"), exist_ok=True)
    with open(os.path.join(root, "Inbox", b["id"] + ".json"), "w") as fh:
        json.dump(b, fh)
    print("wrote inbox board")
