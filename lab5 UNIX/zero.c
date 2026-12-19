#include <linux/bio.h>
#include <linux/blkdev.h>
#include <linux/highmem.h>
#include <linux/module.h>
#include <linux/numa.h>
#include <linux/sizes.h>
#include <linux/string.h>

#define BLK_NAME "my_zero"
#define BLOCK_COUNT (SZ_16M >> SECTOR_SHIFT)

static struct gendisk *zero_device;

static void zero_process_bio(struct bio *request)
{
    struct bio_vec part;
    struct bvec_iter position;

    if (bio_op(request) != REQ_OP_READ) {
        request->bi_status = BLK_STS_NOTSUPP;
        bio_endio(request);
        return;
    }

    bio_for_each_segment(part, request, position) {
        void *data = bvec_kmap_local(&part);

        memset(data, 0, part.bv_len);
        kunmap_local(data);
        flush_dcache_page(part.bv_page);
    }

    bio_endio(request);
}

static const struct block_device_operations my_zero_ops = {
    .owner = THIS_MODULE,
    .submit_bio = zero_process_bio,
};

static int __init my_zero_start(void)
{
    struct queue_limits queue_config = {
        .logical_block_size = SECTOR_SIZE,
        .physical_block_size = SECTOR_SIZE,
    };

    struct gendisk *new_disk;
    int result;

    new_disk = blk_alloc_disk(&queue_config, NUMA_NO_NODE);
    if (IS_ERR(new_disk))
        return PTR_ERR(new_disk);

    new_disk->fops = &my_zero_ops;
    new_disk->flags |= GENHD_FL_NO_PART;
    strscpy(new_disk->disk_name, BLK_NAME,
            sizeof(new_disk->disk_name));

    set_capacity(new_disk, BLOCK_COUNT);
    set_disk_ro(new_disk, true);

    result = add_disk(new_disk);
    if (result) {
        put_disk(new_disk);
        return result;
    }

    zero_device = new_disk;

    return 0;
}

static void __exit my_zero_stop(void)
{
    del_gendisk(zero_device);
    put_disk(zero_device);
}

module_init(my_zero_start);
module_exit(my_zero_stop);

MODULE_LICENSE("GPL");
