# How to publish this portfolio on GitHub

Folder ready to upload:

`E:\Downloads\job-search\github-portfolio`

## Option A — GitHub website (easiest)

1. Go to https://github.com/new
2. Repo name example: `fivem-qbcore-portfolio`
3. Public
4. **Do not** add a README on GitHub (we already have one)
5. Create repository
6. On the next page, use “uploading an existing file” **or** run Option B in a terminal

## Option B — Git command line

```powershell
cd "E:\Downloads\job-search\github-portfolio"
git init
git add .
git commit -m "Add FiveM QBCore portfolio resources"
git branch -M main
git remote add origin https://github.com/YOUR_USERNAME/fivem-qbcore-portfolio.git
git push -u origin main
```

Replace `YOUR_USERNAME` with your GitHub username.

## After it’s live

1. Add the GitHub link to your Seek profile / resume (optional one-liner under Additional Information)
2. Keep applying to TELUS / Outlier / Seek — this is a bonus, not a blocker

## Do not upload

- Your full `txData` / QBCore server folder
- `secrets.cfg`, licenses, database dumps, player data
- Paid resources (Gabz, rcore, 17mov, etc.)
