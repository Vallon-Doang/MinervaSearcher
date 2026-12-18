# Minerva Searcher

Hi, seems like you've stumbled upon this small tool I made.

This is a simple bash script that I created in order to simplify my process of retrieving and downloading games on Minerva Archive.
Since the torrent was a multifile and it has thousands of games.

---

## How to use

1. Install aria2:

   ```bash
   sudo apt install aria2
   ```

2. Put your `.torrent` files in the `torrents/` folder.

3. Run the script:

   ```bash
   chmod +x MinervaSearch.sh
   ./MinervaSearch.sh
   ```

If there is only one torrent, it is selected automatically. If there are several, you'll get a numbered menu to pick one.

### Menu

1. **Search for a game** — search by name, browse the paginated results with `n`/`p`, then enter a File ID to download (or press Enter / `c` to cancel).
2. **Download by File ID** — skip the search if you already know the File ID (or press Enter / `c` to cancel).
3. **Change torrent** — pick a different `.torrent` file without restarting the script.
4. **Exit**

Every action returns to the main menu, so you can search and download repeatedly. Downloads go to `./Downloads` by default, or to a destination you enter when prompted.

This works with multifile torrents, including large ones with thousands of files.

## Disclaimer

This tool is a general-purpose command-line utility built for managing, searching, and selectively downloading multi-file `.torrent` archives via `aria2c`.

- **No Hosting or Redistribution:** This repository does not host, index, link to, or distribute any copyrighted files, torrents, or external databases.
- **User Responsibility:** Users are solely responsible for ensuring that their use of this software complies with local laws and the intellectual property rights of content owners. The developer assumes no liability for any misuse of this software.
