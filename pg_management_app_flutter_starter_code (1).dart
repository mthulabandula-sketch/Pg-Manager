// Flutter PG Management App with Hive, Rent Notifications, Sharing Type, and Dashboard

import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:hive/hive.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

part 'tenant_model.g.dart';

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tz.initializeTimeZones();

  const AndroidInitializationSettings initializationSettingsAndroid =
      AndroidInitializationSettings('@mipmap/ic_launcher');

  const InitializationSettings initializationSettings = InitializationSettings(
    android: initializationSettingsAndroid,
  );

  await flutterLocalNotificationsPlugin.initialize(initializationSettings);

  await Hive.initFlutter();
  Hive.registerAdapter(TenantAdapter());
  await Hive.openBox<Tenant>('tenants');

  runApp(const PGApp());
}

@HiveType(typeId: 0)
class Tenant extends HiveObject {
  @HiveField(0)
  String name;
  @HiveField(1)
  String room;
  @HiveField(2)
  double rent;
  @HiveField(3)
  DateTime joinDate;
  @HiveField(4)
  bool isPaid;
  @HiveField(5)
  bool isStaying;
  @HiveField(6)
  String sharingType;

  Tenant({
    required this.name,
    required this.room,
    required this.rent,
    required this.joinDate,
    this.isPaid = false,
    this.isStaying = true,
    required this.sharingType,
  });
}

class PGApp extends StatelessWidget {
  const PGApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PG Manager',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(primarySwatch: Colors.indigo),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final Box<Tenant> tenantBox = Hive.box<Tenant>('tenants');

  @override
  void initState() {
    super.initState();
    resetRentStatus();
    scheduleAllNotifications();
  }

  void resetRentStatus() {
    final today = DateTime.now();
    for (var tenant in tenantBox.values) {
      if (tenant.joinDate.day == today.day && tenant.isPaid) {
        tenant.isPaid = false;
        tenant.save();
      }
    }
  }

  void scheduleAllNotifications() {
    for (var tenant in tenantBox.values) {
      if (tenant.isStaying) {
        scheduleRentNotification(tenant);
      }
    }
  }

  Future<void> scheduleRentNotification(Tenant tenant) async {
    final now = DateTime.now();
    DateTime nextDueDate = DateTime(
      now.year,
      now.month,
      tenant.joinDate.day,
      9,
      0,
    );

    if (nextDueDate.isBefore(now)) {
      nextDueDate = DateTime(now.year, now.month + 1, tenant.joinDate.day, 9, 0);
    }

    await flutterLocalNotificationsPlugin.zonedSchedule(
      tenant.key.hashCode,
      'Rent Reminder',
      'Rent is due for ${tenant.name} (Room ${tenant.room})',
      tz.TZDateTime.from(nextDueDate, tz.local),
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'rent_channel',
          'Rent Reminders',
          channelDescription: 'Reminders for tenant rent due dates',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      androidAllowWhileIdle: true,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.dayOfMonthAndTime,
    );
  }

  void addTenant(Tenant t) {
    tenantBox.add(t);
    scheduleRentNotification(t);
    setState(() {});
  }

  void deleteTenant(int index) {
    tenantBox.deleteAt(index);
    setState(() {});
  }

  int getTotalTenants() => tenantBox.length;

  int getTotalPaid() => tenantBox.values.where((t) => t.isPaid).length;

  int getTotalDue() => tenantBox.values.where((t) => !t.isPaid).length;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('PG Manager')),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          final result = await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AddTenantPage()),
          );
          if (result != null) addTenant(result);
        },
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          Card(
            margin: const EdgeInsets.all(8),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Text('Total: ${getTotalTenants()}'),
                  Text('Paid: ${getTotalPaid()}'),
                  Text('Due: ${getTotalDue()}'),
                ],
              ),
            ),
          ),
          Expanded(
            child: ValueListenableBuilder(
              valueListenable: tenantBox.listenable(),
              builder: (context, Box<Tenant> box, _) {
                if (box.isEmpty) return const Center(child: Text('No tenants added'));
                return ListView.builder(
                  itemCount: box.length,
                  itemBuilder: (context, index) {
                    final tenant = box.getAt(index)!;
                    return Card(
                      margin: const EdgeInsets.all(8),
                      child: ListTile(
                        title: Text('${tenant.name} (Room ${tenant.room})'),
                        subtitle: Text('${tenant.isPaid ? 'Paid' : 'Due'} | ${tenant.sharingType} sharing'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: Icon(
                                Icons.check_circle,
                                color: tenant.isPaid ? Colors.green : Colors.grey,
                              ),
                              onPressed: () {
                                tenant.isPaid = true;
                                tenant.save();
                                setState(() {});
                              },
                            ),
                            IconButton(
                              icon: Icon(
                                tenant.isStaying ? Icons.person : Icons.person_off,
                                color: tenant.isStaying ? Colors.blue : Colors.grey,
                              ),
                              onPressed: () {
                                tenant.isStaying = !tenant.isStaying;
                                tenant.save();
                                setState(() {});
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete, color: Colors.red),
                              onPressed: () => deleteTenant(index),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class AddTenantPage extends StatefulWidget {
  const AddTenantPage({super.key});

  @override
  State<AddTenantPage> createState() => _AddTenantPageState();
}

class _AddTenantPageState extends State<AddTenantPage> {
  final nameCtrl = TextEditingController();
  final roomCtrl = TextEditingController();
  final rentCtrl = TextEditingController();
  String sharingType = 'Single';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add Tenant')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Name')),
            TextField(controller: roomCtrl, decoration: const InputDecoration(labelText: 'Room No')),
            TextField(controller: rentCtrl, decoration: const InputDecoration(labelText: 'Monthly Rent'), keyboardType: TextInputType.number),
            const SizedBox(height: 10),
            DropdownButton<String>(
              value: sharingType,
              items: const [
                DropdownMenuItem(value: 'Single', child: Text('Single Sharing')),
                DropdownMenuItem(value: 'Double', child: Text('Double Sharing')),
                DropdownMenuItem(value: 'Triple', child: Text('Triple Sharing')),
              ],
              onChanged: (value) {
                if (value != null) setState(() => sharingType = value);
              },
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () {
                Tenant newTenant = Tenant(
                  name: nameCtrl.text,
                  room: roomCtrl.text,
                  rent: double.parse(rentCtrl.text),
                  joinDate: DateTime.now(),
                  sharingType: sharingType,
                );
                Navigator.pop(context, newTenant);
              },
              child: const Text('Save'),
            )
          ],
        ),
      ),
    );
  }
}