// SPDX-License-Identifier: GPL-2.0-only
/*
 * kalipro_ctrl.c — Custom Netfilter & Privacy Control Kernel Module
 * Target: Samsung Galaxy A52s 5G (a52sxq, 5.4.302-KaliPro-a52sxq+)
 * Built against: LineageOS/android_kernel_samsung_sm7325 (GPL-2.0-only)
 *
 * Exposes /proc/kalipro/ (root-only 0600):
 *   status   (RO) : live mode flags and dropped-packet counter
 *   tor_only (RW) : 0=normal, 1=kernel Netfilter kill-switch
 *                   (allows only lo, usb0 172.16.42.0/24, and Tor UID)
 *   tor_uid  (RW) : UID allowed to egress directly when tor_only=1
 *                   (default: 102, override with `id -u debian-tor`)
 */

#include <linux/module.h>
#include <linux/kernel.h>
#include <linux/init.h>
#include <linux/proc_fs.h>
#include <linux/seq_file.h>
#include <linux/uaccess.h>
#include <linux/netfilter.h>
#include <linux/netfilter_ipv4.h>
#include <linux/netfilter_ipv6.h>
#include <linux/ip.h>
#include <linux/ipv6.h>
#include <linux/skbuff.h>
#include <linux/netdevice.h>
#include <linux/socket.h>
#include <linux/cred.h>
#include <linux/atomic.h>

#define KALIPRO_DIR "kalipro"

static struct proc_dir_entry *kp_dir;
static atomic_t kp_tor_only = ATOMIC_INIT(0);
static atomic_t kp_tor_uid  = ATOMIC_INIT(102);
static atomic64_t kp_dropped_v4 = ATOMIC_INIT(0);
static atomic64_t kp_dropped_v6 = ATOMIC_INIT(0);

static bool is_exempt_iface(const struct net_device *out)
{
	if (!out)
		return true;
	if (strcmp(out->name, "lo") == 0)
		return true;
	if (strncmp(out->name, "usb", 3) == 0 ||
	    strncmp(out->name, "ncm", 3) == 0)
		return true;
	return false;
}

static bool is_tor_socket_owner(const struct sk_buff *skb)
{
	uid_t allowed = (uid_t)atomic_read(&kp_tor_uid);
	struct sock *sk;
	kuid_t sk_uid;

	if (!skb || !skb->sk)
		return false;

	sk = skb->sk;
	if (!sk_fullsock(sk))
		return false;

	sk_uid = sk->sk_uid;
	if (uid_valid(sk_uid) && from_kuid(&init_user_ns, sk_uid) == allowed)
		return true;

	/* Allow kernel/root DNS/redirected sockets only on loopback (handled above) */
	return false;
}

static unsigned int kp_hook_v4(void *priv, struct sk_buff *skb,
			       const struct nf_hook_state *state)
{
	struct iphdr *iph;

	if (!atomic_read(&kp_tor_only))
		return NF_ACCEPT;

	if (!state || is_exempt_iface(state->out))
		return NF_ACCEPT;

	iph = ip_hdr(skb);
	if (iph) {
		u32 daddr = ntohl(iph->daddr);
		/* Always allow loopback 127.0.0.0/8 and USB rescue 172.16.42.0/24 */
		if ((daddr & 0xff000000U) == 0x7f000000U ||
		    (daddr & 0xffffff00U) == 0xac102a00U)
			return NF_ACCEPT;
	}

	if (is_tor_socket_owner(skb))
		return NF_ACCEPT;

	atomic64_inc(&kp_dropped_v4);
	return NF_DROP;
}

static unsigned int kp_hook_v6(void *priv, struct sk_buff *skb,
			       const struct nf_hook_state *state)
{
	if (!atomic_read(&kp_tor_only))
		return NF_ACCEPT;

	if (!state || is_exempt_iface(state->out))
		return NF_ACCEPT;

	/* Drop all non-exempt IPv6 egress in Tor-only mode to prevent leaks */
	atomic64_inc(&kp_dropped_v6);
	return NF_DROP;
}

static struct nf_hook_ops kp_ops_v4 = {
	.hook     = kp_hook_v4,
	.pf       = NFPROTO_IPV4,
	.hooknum  = NF_INET_LOCAL_OUT,
	.priority = NF_IP_PRI_LAST,
};

static struct nf_hook_ops kp_ops_v6 = {
	.hook     = kp_hook_v6,
	.pf       = NFPROTO_IPV6,
	.hooknum  = NF_INET_LOCAL_OUT,
	.priority = NF_IP6_PRI_LAST,
};

static int kp_status_show(struct seq_file *m, void *v)
{
	seq_printf(m, "module=kalipro_ctrl\n");
	seq_printf(m, "tor_only=%d\n", atomic_read(&kp_tor_only));
	seq_printf(m, "tor_uid=%d\n", atomic_read(&kp_tor_uid));
	seq_printf(m, "dropped_v4=%lld\n", (long long)atomic64_read(&kp_dropped_v4));
	seq_printf(m, "dropped_v6=%lld\n", (long long)atomic64_read(&kp_dropped_v6));
	return 0;
}

static int kp_status_open(struct inode *inode, struct file *file)
{
	return single_open(file, kp_status_show, NULL);
}

static const struct file_operations kp_status_fops = {
	.owner   = THIS_MODULE,
	.open    = kp_status_open,
	.read    = seq_read,
	.llseek  = seq_lseek,
	.release = single_release,
};

static int kp_tor_only_show(struct seq_file *m, void *v)
{
	seq_printf(m, "%d\n", atomic_read(&kp_tor_only));
	return 0;
}

static int kp_tor_only_open(struct inode *inode, struct file *file)
{
	return single_open(file, kp_tor_only_show, NULL);
}

static ssize_t kp_tor_only_write(struct file *file, const char __user *buf,
				 size_t count, loff_t *ppos)
{
	char kbuf[16];
	int val;

	if (count == 0 || count >= sizeof(kbuf))
		return -EINVAL;
	if (copy_from_user(kbuf, buf, count))
		return -EFAULT;
	kbuf[count] = '\0';

	if (kstrtoint(strim(kbuf), 10, &val) || (val != 0 && val != 1))
		return -EINVAL;

	atomic_set(&kp_tor_only, val);
	pr_info("kalipro_ctrl: tor_only kill-switch set to %d (tor_uid=%d)\n",
		val, atomic_read(&kp_tor_uid));
	return count;
}

static const struct file_operations kp_tor_only_fops = {
	.owner   = THIS_MODULE,
	.open    = kp_tor_only_open,
	.read    = seq_read,
	.write   = kp_tor_only_write,
	.llseek  = seq_lseek,
	.release = single_release,
};

static int kp_tor_uid_show(struct seq_file *m, void *v)
{
	seq_printf(m, "%d\n", atomic_read(&kp_tor_uid));
	return 0;
}

static int kp_tor_uid_open(struct inode *inode, struct file *file)
{
	return single_open(file, kp_tor_uid_show, NULL);
}

static ssize_t kp_tor_uid_write(struct file *file, const char __user *buf,
				size_t count, loff_t *ppos)
{
	char kbuf[16];
	int val;

	if (count == 0 || count >= sizeof(kbuf))
		return -EINVAL;
	if (copy_from_user(kbuf, buf, count))
		return -EFAULT;
	kbuf[count] = '\0';

	if (kstrtoint(strim(kbuf), 10, &val) || val < 0 || val > 65535)
		return -EINVAL;

	atomic_set(&kp_tor_uid, val);
	pr_info("kalipro_ctrl: tor_uid set to %d\n", val);
	return count;
}

static const struct file_operations kp_tor_uid_fops = {
	.owner   = THIS_MODULE,
	.open    = kp_tor_uid_open,
	.read    = seq_read,
	.write   = kp_tor_uid_write,
	.llseek  = seq_lseek,
	.release = single_release,
};

static int __init kalipro_ctrl_init(void)
{
	int ret;

	kp_dir = proc_mkdir(KALIPRO_DIR, NULL);
	if (!kp_dir)
		return -ENOMEM;

	if (!proc_create("status", 0400, kp_dir, &kp_status_fops) ||
	    !proc_create("tor_only", 0600, kp_dir, &kp_tor_only_fops) ||
	    !proc_create("tor_uid", 0600, kp_dir, &kp_tor_uid_fops)) {
		remove_proc_subtree(KALIPRO_DIR, NULL);
		return -ENOMEM;
	}

	ret = nf_register_net_hook(&init_net, &kp_ops_v4);
	if (ret) {
		remove_proc_subtree(KALIPRO_DIR, NULL);
		return ret;
	}

	ret = nf_register_net_hook(&init_net, &kp_ops_v6);
	if (ret) {
		nf_unregister_net_hook(&init_net, &kp_ops_v4);
		remove_proc_subtree(KALIPRO_DIR, NULL);
		return ret;
	}

	pr_info("kalipro_ctrl: loaded (/proc/kalipro ready, Netfilter kill-switch active)\n");
	return 0;
}

static void __exit kalipro_ctrl_exit(void)
{
	nf_unregister_net_hook(&init_net, &kp_ops_v6);
	nf_unregister_net_hook(&init_net, &kp_ops_v4);
	remove_proc_subtree(KALIPRO_DIR, NULL);
	pr_info("kalipro_ctrl: unloaded\n");
}

module_init(kalipro_ctrl_init);
module_exit(kalipro_ctrl_exit);

MODULE_LICENSE("GPL");
MODULE_AUTHOR("KaliPro-a52sxq");
MODULE_DESCRIPTION("Custom Netfilter Tor kill-switch & privacy control module for A52s 5G");
