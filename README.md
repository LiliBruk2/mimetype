# Bash  
A Bash script for automatically extracting compressed archives (tar, zip, gz, etc.).  

---

## 📌 Description  
This script extracts various types of compressed files, including **nested archives** (archives inside archives).  
It detects the file type (using MIME type), counts successful and failed extractions, and supports recursive operation.  

---

## ⚙️ Prerequisites  
- Linux/Unix system with Bash  
- Installed tools: `tar`, `unzip`, `gzip`, `bzip2`, `xz`, `file`  

---

## 🚀 Usage  
Make the script executable and run it with options:  

```bash
chmod +x unpack.sh
./unpack.sh [options] <file1> <file2> ...
