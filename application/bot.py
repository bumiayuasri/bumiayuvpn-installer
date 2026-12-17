import os
import logging
import asyncio
import html
from pathlib import Path

from dotenv import load_dotenv
from telegram import Update, InlineKeyboardButton, InlineKeyboardMarkup
from telegram.ext import ApplicationBuilder, CommandHandler, CallbackQueryHandler, MessageHandler, filters, ContextTypes

CONFIG_DIR = Path(os.getenv("BUMIAYUVPN_CONFIG_DIR", "/etc/bumiayuvpn"))
load_dotenv(CONFIG_DIR / "bumiayuvpn.env")

import database
import account_manager

TOKEN = os.getenv("BOT_TOKEN", "")
ADMIN_ID = int(os.getenv("ADMIN_ID", "0"))
GROUP_ID = os.getenv("CHANNEL_ID", "")
ENABLE_CREATE = os.getenv("ENABLE_ACCOUNT_CREATION", "false").lower() == "true"

logging.basicConfig(level=os.getenv("LOG_LEVEL", "INFO"), format="%(asctime)s %(levelname)s %(name)s: %(message)s")
log = logging.getLogger("bumiayuvpn.bot")


def home_keyboard():
    return InlineKeyboardMarkup([
        [InlineKeyboardButton("Buat Akun VPN", callback_data="create")],
        [InlineKeyboardButton("Akun Saya", callback_data="mine"), InlineKeyboardButton("Panduan", callback_data="guide")],
        [InlineKeyboardButton("Verifikasi Grup", callback_data="verify")],
        [InlineKeyboardButton("BELI AKUN PREMIUM", url="https://t.me/bmysrv_bot")]
    ])


def join_keyboard():
    return InlineKeyboardMarkup([
        [InlineKeyboardButton("Gabung Grup", url="https://t.me/vpn_bumiayu")],
        [InlineKeyboardButton("Saya Sudah Bergabung", callback_data="verify")]
    ])


def protocol_keyboard():
    items = [
        ("SSH + SlowDNS | Unlimited", "ssh_slowdns"),
        ("VLESS | 10 GiB", "vless"), ("VMESS | 10 GiB", "vmess"),
        ("TROJAN | 10 GiB", "trojan"), ("SHADOWSOCKS | 10 GiB", "shadowsocks")
    ]
    return InlineKeyboardMarkup([[InlineKeyboardButton(label, callback_data="proto:" + proto)] for label, proto in items] + [[InlineKeyboardButton("Kembali", callback_data="home")]])


async def is_member(bot, user_id):
    if not GROUP_ID:
        return True
    try:
        member = await bot.get_chat_member(GROUP_ID, user_id)
        return member.status in ("member", "administrator", "creator")
    except Exception:
        log.exception("Group membership check failed")
        return False


async def start(update: Update, context: ContextTypes.DEFAULT_TYPE):
    user = update.effective_user
    database.register_user(user.id, user.username or "", user.first_name or "")
    if database.is_blocked(user.id):
        await update.effective_message.reply_text("Akses Anda dibatasi administrator.")
        return
    if not await is_member(context.bot, user.id):
        await update.effective_message.reply_text("Gabung @vpn_bumiayu terlebih dahulu.", reply_markup=join_keyboard())
        return
    await update.effective_message.reply_text(
        "BUMIAYUVPN FREE VPN\n\nKapasitas maksimum: 100 akun aktif/pending\nSSH + SlowDNS: Unlimited\nXray: 10 GiB per akun\nMasa aktif maksimum: 7 hari",
        reply_markup=home_keyboard()
    )


async def admin(update: Update, context: ContextTypes.DEFAULT_TYPE):
    if update.effective_user.id != ADMIN_ID:
        await update.effective_message.reply_text("Akses administrator ditolak.")
        return
    stats = database.get_stats()
    keyboard = InlineKeyboardMarkup([[InlineKeyboardButton("RESET USER", callback_data="admin_reset")]])
    await update.effective_message.reply_text(
        "BUMIAYUVPN ADMIN\n\n"
        f"Pengguna: {stats['users']}\nAktif: {stats['active']}\n"
        f"Pending: {stats['pending']}\nSlot tersedia: {stats['available']}",
        reply_markup=keyboard
    )


async def reset_input(update: Update, context: ContextTypes.DEFAULT_TYPE):
    if update.effective_chat.type != "private" or update.effective_user.id != ADMIN_ID:
        return
    if not context.user_data.get("await_reset"):
        return
    raw = (update.effective_message.text or "").strip()
    if not raw.isdigit():
        await update.effective_message.reply_text("Telegram ID harus berupa angka.")
        return
    target = int(raw)
    with database.connect() as db:
        row = db.execute(
            "SELECT id,username,protocol FROM accounts WHERE telegram_id=? AND status='active' ORDER BY id DESC LIMIT 1",
            (target,)
        ).fetchone()
    context.user_data["await_reset"] = False
    if not row:
        await update.effective_message.reply_text("Akun aktif tidak ditemukan.")
        return
    context.user_data["reset_target"] = target
    context.user_data["reset_account"] = row["id"]
    keyboard = InlineKeyboardMarkup([
        [InlineKeyboardButton("YA, HAPUS", callback_data="admin_reset_yes")],
        [InlineKeyboardButton("BATAL", callback_data="admin_reset_no")]
    ])
    await update.effective_message.reply_text(
        f"Konfirmasi hapus akun {html.escape(str(row['username']))} ({html.escape(str(row['protocol']))}) milik Telegram ID {target}?",
        reply_markup=keyboard
    )


async def callbacks(update: Update, context: ContextTypes.DEFAULT_TYPE):
    q = update.callback_query
    await q.answer()
    user = q.from_user
    action = q.data
    if q.message.chat.type != "private":
        return

    if action.startswith("admin_reset"):
        if user.id != ADMIN_ID:
            await q.edit_message_text("Akses administrator ditolak.")
            return
        if action == "admin_reset":
            context.user_data["await_reset"] = True
            await q.edit_message_text("Kirim Telegram ID pengguna yang ingin direset.")
            return
        if action == "admin_reset_no":
            context.user_data.pop("reset_target", None)
            context.user_data.pop("reset_account", None)
            await q.edit_message_text("Reset dibatalkan.")
            return
        target = context.user_data.get("reset_target")
        account_id = context.user_data.get("reset_account")
        if not target or not account_id:
            await q.edit_message_text("Data reset tidak ditemukan. Ulangi /admin.")
            return
        try:
            await asyncio.to_thread(account_manager.delete_account, account_id, target)
            context.user_data.pop("reset_target", None)
            context.user_data.pop("reset_account", None)
            await q.edit_message_text("Akun berhasil dicabut dan slot dikembalikan.")
        except Exception:
            log.exception("Admin reset failed")
            await q.edit_message_text("Reset gagal. Periksa log server; slot tetap ditahan.")
        return

    if database.is_blocked(user.id):
        await q.edit_message_text("Akses Anda dibatasi administrator.")
        return
    if action != "home" and not await is_member(context.bot, user.id):
        await q.edit_message_text("Anda wajib bergabung ke @vpn_bumiayu.", reply_markup=join_keyboard())
        return

    if action == "home":
        await q.edit_message_text("Gunakan /start untuk membuka menu utama.")
    elif action == "verify":
        if await is_member(context.bot, user.id):
            await q.edit_message_text("Verifikasi berhasil. Gunakan /start.")
        else:
            await q.edit_message_text("Keanggotaan belum terdeteksi.", reply_markup=join_keyboard())
    elif action == "create":
        if not ENABLE_CREATE:
            await q.edit_message_text("Pembuatan akun sedang dinonaktifkan administrator.")
            return
        if database.get_account(user.id):
            await q.edit_message_text("Anda sudah memiliki akun aktif.")
            return
        if database.get_stats()["occupied"] >= account_manager.MAX_ACCOUNTS:
            await q.edit_message_text("Kapasitas akun sedang penuh.")
            return
        await q.edit_message_text("Pilih protokol:", reply_markup=protocol_keyboard())
    elif action.startswith("proto:"):
        if not ENABLE_CREATE:
            await q.edit_message_text("Pembuatan akun sedang dinonaktifkan administrator.")
            return
        protocol = action.split(":", 1)[1].lower()
        if protocol not in account_manager.ALL_PROTOCOLS:
            await q.edit_message_text("Protokol tidak dikenal.")
            return
        await q.edit_message_text("Permintaan diproses. Mohon tunggu.")
        try:
            result = await asyncio.to_thread(account_manager.create_account, user.id, protocol)
            if protocol == "ssh_slowdns":
                info = result["slowdns"] or {}
                text = (
                    "BUMIAYUVPN SSH + SLOWDNS\n\n"
                    f"Username: <code>{html.escape(str(result['username']))}</code>\n"
                    f"Password: <code>{html.escape(str(result['password']))}</code>\n"
                    f"Server: <code>{html.escape(str(info.get('ssh_host','')))}</code>\n"
                    f"SSH Port: <code>{html.escape(str(info.get('ssh_port','')))}</code>\n"
                    f"Host: <code>{html.escape(str(info.get('slowdns_domain','')))}</code>\n"
                    f"NS HC: <code>{html.escape(str(info.get('nameserver','')))}</code>\n"
                    f"Public Key: <code>{html.escape(str(info.get('public_key','')))}</code>\n"
                    f"Expired: <code>{html.escape(str(result['expiry']))}</code>\nKuota: Unlimited"
                )
            else:
                text = (
                    f"BUMIAYUVPN {protocol.upper()}\n\n"
                    f"Username: <code>{html.escape(str(result['username']))}</code>\n"
                    f"Credential: <code>{html.escape(str(result['credential']))}</code>\n"
                    f"Expired: <code>{html.escape(str(result['expiry']))}</code>\n"
                    f"Kuota: {html.escape(str(result['quota']))}\n\nCONFIGURATION:\n"
                    + "\n\n".join(f"<code>{html.escape(str(link))}</code>" for link in result["links"])
                )
            await q.message.reply_text(text, parse_mode="HTML")
        except Exception as exc:
            log.exception("Account creation failed")
            await q.message.reply_text(f"Pembuatan akun gagal: {str(exc)[:250]}")
    elif action == "mine":
        row = account_manager.get_my_account(user.id)
        if not row:
            await q.edit_message_text("Anda belum memiliki akun aktif.")
        else:
            await q.edit_message_text(
                f"AKUN SAYA\nProtokol: {html.escape(str(row['protocol']))}\nUsername: {html.escape(str(row['username']))}\nExpired: {html.escape(str(row['expires_at']))}"
            )
    elif action == "guide":
        await q.edit_message_text("PANDUAN\n1. Gabung @vpn_bumiayu.\n2. Verifikasi.\n3. Pilih Buat Akun VPN.\n4. Pilih protokol.")


def main():
    if not TOKEN or not ADMIN_ID:
        raise RuntimeError("BOT_TOKEN dan ADMIN_ID wajib dikonfigurasi.")
    database.init_db()
    app = ApplicationBuilder().token(TOKEN).build()
    app.add_handler(CommandHandler("start", start, filters=filters.ChatType.PRIVATE))
    app.add_handler(CommandHandler("admin", admin, filters=filters.ChatType.PRIVATE))
    app.add_handler(CallbackQueryHandler(callbacks))
    app.add_handler(MessageHandler(filters.TEXT & ~filters.COMMAND, reset_input))
    log.info("BUMIAYUVPN bot starting")
    app.run_polling()


if __name__ == "__main__":
    main()
