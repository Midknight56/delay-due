# Test Delay Due

Open the supplied web link in Chrome or install and open the supplied Android app. iPhone: there is no TestFlight link. Build the app from this repo on a Mac with Xcode, as **iPhone** in README.md. Use a fresh workspace and the practice data below. Save the [practice notice](judge/notice.png) and [practice tariff](judge/practice-terms.txt) to the device first.

## Walk through a delay

1. **Take the tour.** Read **Know what the airline owes.** Press **Next** twice. You should see **Works in airplane mode.** and then **Claim on time.** Press **Start**.
2. **Set up offline use.** Keep **Canada** under **Rule pack** and **CAD** under **Currency**. Press **Start**. **Cases** shows **No open cases yet.** In **More**, turn off **Sync my data** and open **On device model**. Use **Get the model** if offered. When it says **Ready. Works with no signal.**, turn off Wi Fi and mobile data. Look for **Offline**. On Android, press **Back**. Return to **Cases**.
3. **Save the flight.** Press **New delay**, **Flight**, then **Paste booking**. Enter the practice booking below in **Booking text** and press **Read paste**. Check **Flight number**, **Incident date**, **Scheduled arrival**, **Booking reference**, and **Passenger names** against the booking. Each shows **Read from your paste**. Keep **Delay**. On web, enter November 23, 2026 at 5:20 PM in **Actual arrival** and `-05:00` in **Actual UTC offset**. Check that **Scheduled UTC offset** also shows `-05:00`. On Android, enter `2026-11-23T17:20:00-05:00` in **Actual arrival**. Choose **Large** under **Carrier size** and **14 days or less before departure** under **When were you told?** Press **Save flight**. **Flight** now shows **ZZ123**. The device model reads the booking. The app saves the reviewed fields here.
4. **Read the notice.** Open **Airline's words**, press **Photo**, and select the practice notice. Check **Notice text** before pressing **Confirm and read**. **Verdict** should show **6 h 20 min late**, **Under section 19 this pays $700.**, and **Claim by Nov 22, 2027**. Press **Why** to see **Section 19(1)**. The device model copies the words and reads the reason. The app removes personal details before reading the reason. Built in rules work out the delay, amount, and claim date. Nothing is sent.
5. **Keep evidence.** Close **Verdict** and open **Evidence**. Set **Evidence date** to November 23, 2026 and type **Gate board showed the delay.** in **Note**. Press **Add note**. Use **Add photo** and **Save photo** to save a copy of the practice notice as evidence. Check for the note and the photo. Close **Evidence**. The case shows **2 evidence entries**. Both stay on this device in this walk.
6. **Get back online.** In **More**, turn on **Cloud help** and press **Continue**. If eligible, answer **Are you 18 or older?** and **Where do you live?** with your own details, then press **Continue**. **Cloud help** should be on for a supported country. Return to **Cases** and open **ZZ123**.
7. **Compare two readings.** Open **Verdict** and press **Second reader**. **What goes up** should show **Crew scheduling error** without the practice name or booking code. Press **Send**. Look for **Readers agree** and the same amount. If you see **Readers differ**, compare the quotes and choose the reason that fits. The cloud gets the cleaned notice text and instructions for reading it. The rules that work out the amount still run on the device.
8. **Draft the letter.** Close **Verdict**. Open **Letter** and press **Write**. Read **What goes up**, then press **Send**. Check **Letter subject** and **Letter body** for the $700 claim and section 19(1). The app adds the practice name and booking code on this device. Press **Edit**, change the opening words, and press **Done**. **Copy**, **Share**, and **PDF** are available. On web, open **PDF** and close the print view. On Android, press **Copy** and look for **Letter copied.** Use **Share** to view the sharing options, then close them. The cloud gets the flight number, incident date, delay length, reason and quote, amount, rule section, and rule pack name.
9. **Read a tariff.** Close **Letter**. Open **More**, then **Rule pack**. Look for **Canada Air Passenger Protection Regulations**. Press **Load your airline's tariff**, choose the practice tariff, and press **Review tariff text**. In **What goes up**, check for **Keep the receipt.**, then press **Send**. Open the card about receipts under **Tariff cards** and check the quote. The cloud gets the text of the file and instructions for finding useful passages. The app keeps only quotes it can match to the file.
10. **Check the record of model use.** Press **Back** twice to return to **More**. Open **Ledger**. Look for the device readings and the cloud readings for **Second reader**, **Claim letter**, and **Read tariff**. Return to **Cases** and open **ZZ123**.
11. **Set reminders.** Open **Reminders**. Set **Sent on** to November 23, 2026 and press **Mark as sent**. Set **Received on** to November 24, 2026 and press **Save received date**. **Answer due** shows December 24, 2026. Press **Add to calendar** to open or save the calendar file. Dates come from the rules on the device.
12. **Finish the case.** Set **Answered on** to November 25, 2026 and press **Mark answered**. Close **Reminders**, press **Back**, and switch from **Open** to **Done**. Look for **ZZ123** marked **Answered**.

If the device model is unavailable, type the booking fields from the practice booking. In **Airline's words**, use **Type** or **Paste** to enter **Crew scheduling error**. If asked to pick a reason, choose **Within the airline's control**. If cloud help is unavailable, **Write** can still make the short letter from the saved case.

At step 7, after **Send**, the reason line updates to **This reads as: within the airline's control.** There is no **Readers agree** line.

At step 15, **Second reader** needs signal. Offline, **Verdict** shows **Second reader waiting** when the notice still needs a reading. If a reading is already waiting, **Second reader** is greyed out. With only the practice reason you picked by hand, **Verdict** shows **Your choice: within the airline's control.** There is no device verdict to compare. Go online. The waiting reading goes up by itself, because **Cloud help** is on, so no **What goes up** box opens.

## When something goes wrong

13. **Missing field.** In a new case, save the flight from the practice booking with **Actual arrival** blank. On web, leave **Actual UTC offset** blank too. In **Airline's words**, enter **Crew scheduling error** and press **Confirm and read**. **Verdict** says **Add the actual arrival first.** The app keeps the case as a draft and skips the reason reader. Go back to **Flight** to add the missing time.
14. **Unreadable notice picture.** In **Airline's words**, enter a line in **Notice text**, then use **Photo** to choose a blank picture. If the reader finds no words, the app says **Type or paste the words** and keeps the typed line. Nothing is sent.
15. **No signal.** In a case with a device verdict and **Cloud help** on, go offline and press **Second reader**. Look for **Second reader waiting**. The saved verdict stays visible. Go online and choose **Not now** in **What goes up**. The waiting request clears without sending the notice.
16. **Cloud turned off.** With flight and verdict saved, use **More** to turn off **Cloud help**, then return to **Letter** and press **Write**. The app says **The app wrote a short letter for you.** and fills it from the saved case without asking to send.
17. **Send held.** With **Cloud help** on, add a line with `Reference q4h7t2.` to a copy of the practice tariff. In **Rule pack**, choose the file and press **Review tariff text**. The app says **Remove personal details before sending.** It sends nothing and creates no waiting request. Remove that line before trying again.

## Practice booking

```text
ZZ123
2026-11-23
2026-11-23T11:00:00-05:00
Q4H7T2
Mira Venn
```
