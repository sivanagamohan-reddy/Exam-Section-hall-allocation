from django.conf import settings
from django.db import migrations, models
import django.db.models.deletion


class Migration(migrations.Migration):

    dependencies = [
        ('accounts', '0010_seat_allocation_models'),
    ]

    operations = [
        migrations.CreateModel(
            name='CoordinatorPermissionConfig',
            fields=[
                ('id', models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name='ID')),
                ('can_access_students', models.BooleanField(default=True)),
                ('can_access_subjects', models.BooleanField(default=True)),
                ('can_access_halls', models.BooleanField(default=True)),
                ('can_access_seat_allocations', models.BooleanField(default=True)),
                ('can_access_view_reports', models.BooleanField(default=True)),
                ('can_access_notifications', models.BooleanField(default=True)),
                ('updated_at', models.DateTimeField(auto_now=True)),
                (
                    'updated_by',
                    models.ForeignKey(
                        blank=True,
                        null=True,
                        on_delete=django.db.models.deletion.SET_NULL,
                        related_name='updated_coordinator_permissions',
                        to=settings.AUTH_USER_MODEL,
                    ),
                ),
            ],
            options={
                'verbose_name': 'Coordinator Permission Config',
                'verbose_name_plural': 'Coordinator Permission Config',
            },
        ),
    ]
