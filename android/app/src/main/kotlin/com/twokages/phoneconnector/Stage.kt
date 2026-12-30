package com.twokages.phoneconnector

/**
 * The pages of the setup, in their order. [number]: which of the numbered steps a page belongs to; 0: to none.
 * [DONE] is no page: the setup is finished.
 */
enum class Stage(val number: Int = 0) {
    WELCOME, DOES, ACCESS(1), BATTERY(2), TEST(3), CHOOSE(4), ADD(4), TRY(5), DONE;

    /** From the test on the app can do something, so the rest may wait. */
    val canWait get() = this in TEST..TRY

    companion object {
        const val STEPS = 5

        /** Where to go on. Facts beat what was stored: without the service there is nothing to go on with. */
        fun resume(stored: Stage, hasService: Boolean) = if (hasService) stored else minOf(stored, ACCESS)
    }
}
