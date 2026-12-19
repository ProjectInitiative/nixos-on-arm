// SPDX-License-Identifier: GPL-2.0
/*
 * n1x_scpsys_dbg — temporary debug helper for the Surface Laptop Ultra (MT8901)
 *
 * Ioremaps the SCPSYS/SPM register window (default 0x1C870000, 64 KiB) and
 * exposes it via debugfs so the power-domain register layout can be read and
 * poked from userspace (CONFIG_STRICT_DEVMEM blocks /dev/mem).
 *
 *   /sys/kernel/debug/n1x_scpsys_dbg/reg
 *        write "0xOFFSET"           select offset
 *        write "0xOFFSET 0xVALUE"   write 32-bit value at offset (and select)
 *        read                       "0xOFFSET 0xVALUE"
 *   /sys/kernel/debug/n1x_scpsys_dbg/dump
 *        read                       64 words (256 bytes) from the selected offset
 *
 * Module params: base=<phys> (default 0x1C870000), size=<bytes> (default 0x10000)
 */
#include <linux/module.h>
#include <linux/kernel.h>
#include <linux/io.h>
#include <linux/debugfs.h>
#include <linux/uaccess.h>

static unsigned long base = 0x1C870000;
static unsigned long size = 0x10000;
module_param(base, ulong, 0444);
module_param(size, ulong, 0444);

static void __iomem *regs;
static struct dentry *dbg;
static unsigned long cur_off;

static ssize_t reg_read(struct file *f, char __user *ubuf, size_t n, loff_t *ppos)
{
	char buf[64];
	int len;

	if (*ppos)
		return 0;
	if (cur_off + 4 > size)
		return -EINVAL;
	len = scnprintf(buf, sizeof(buf), "0x%04lx 0x%08x\n", cur_off, readl(regs + cur_off));
	return simple_read_from_buffer(ubuf, n, ppos, buf, len);
}

static ssize_t reg_write(struct file *f, const char __user *ubuf, size_t n, loff_t *ppos)
{
	char buf[64];
	unsigned long off, val;
	int ret;

	if (n >= sizeof(buf))
		return -EINVAL;
	if (copy_from_user(buf, ubuf, n))
		return -EFAULT;
	buf[n] = '\0';
	ret = sscanf(buf, "%lx %lx", &off, &val);
	if (ret < 1)
		return -EINVAL;
	if (off + 4 > size)
		return -EINVAL;
	cur_off = off;
	if (ret == 2)
		writel((u32)val, regs + off);
	return n;
}

static const struct file_operations reg_fops = {
	.owner = THIS_MODULE,
	.read = reg_read,
	.write = reg_write,
};

static ssize_t dump_read(struct file *f, char __user *ubuf, size_t n, loff_t *ppos)
{
	char buf[64 * 32];
	int len = 0;
	unsigned long off;
	int i;

	if (*ppos)
		return 0;

	for (i = 0; i < 64; i++) {
		off = cur_off + (unsigned long)i * 4;
		if (off + 4 > size)
			break;
		len += scnprintf(buf + len, sizeof(buf) - len, "0x%04lx 0x%08x\n",
				 off, readl(regs + off));
	}
	return simple_read_from_buffer(ubuf, n, ppos, buf, len);
}

static const struct file_operations dump_fops = {
	.owner = THIS_MODULE,
	.read = dump_read,
};

static int __init n1x_scpsys_dbg_init(void)
{
	regs = ioremap(base, size);
	if (!regs)
		return -ENOMEM;

	dbg = debugfs_create_dir("n1x_scpsys_dbg", NULL);
	if (IS_ERR(dbg)) {
		iounmap(regs);
		return PTR_ERR(dbg);
	}

	debugfs_create_file("reg", 0600, dbg, NULL, &reg_fops);
	debugfs_create_file("dump", 0400, dbg, NULL, &dump_fops);
	pr_info("n1x_scpsys_dbg: mapped 0x%lx-0x%lx\n", base, base + size - 1);
	return 0;
}

static void __exit n1x_scpsys_dbg_exit(void)
{
	debugfs_remove_recursive(dbg);
	iounmap(regs);
}

module_init(n1x_scpsys_dbg_init);
module_exit(n1x_scpsys_dbg_exit);

MODULE_DESCRIPTION("Surface Laptop Ultra SCPSYS/SPM register debug window");
MODULE_LICENSE("GPL v2");
