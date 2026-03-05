from django.db import migrations, models
import django.db.models.deletion


class Migration(migrations.Migration):

    dependencies = [
        ('accounts', '0009_halls_models'),
    ]

    operations = [
        migrations.CreateModel(
            name='SeatAllocationRun',
            fields=[
                ('id', models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name='ID')),
                ('exam_date', models.DateField()),
                ('exam_session', models.CharField(max_length=30)),
                ('selected_departments', models.JSONField(blank=True, default=list)),
                ('selected_semesters', models.JSONField(blank=True, default=list)),
                ('selected_subjects', models.JSONField(blank=True, default=list)),
                ('selected_block_ids', models.JSONField(blank=True, default=list)),
                ('selected_floor_ids', models.JSONField(blank=True, default=list)),
                ('selected_hall_ids', models.JSONField(blank=True, default=list)),
                ('total_candidates', models.PositiveIntegerField(default=0)),
                ('total_capacity', models.PositiveIntegerField(default=0)),
                ('allocated_count', models.PositiveIntegerField(default=0)),
                ('unallocated_count', models.PositiveIntegerField(default=0)),
                ('constraint_violations_count', models.PositiveIntegerField(default=0)),
                ('unallocated_student_ids', models.JSONField(blank=True, default=list)),
                ('created_at', models.DateTimeField(auto_now_add=True)),
                ('executed_by', models.ForeignKey(blank=True, null=True, on_delete=django.db.models.deletion.SET_NULL, related_name='seat_allocation_runs', to='accounts.user')),
            ],
            options={
                'ordering': ['-created_at'],
            },
        ),
        migrations.CreateModel(
            name='SeatAllocation',
            fields=[
                ('id', models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name='ID')),
                ('exam_date', models.DateField()),
                ('exam_session', models.CharField(max_length=30)),
                ('seat_row', models.CharField(max_length=3)),
                ('seat_column', models.PositiveIntegerField()),
                ('seat_label', models.CharField(max_length=10)),
                ('subject_code', models.CharField(blank=True, max_length=30)),
                ('constraint_violation', models.BooleanField(default=False)),
                ('created_at', models.DateTimeField(auto_now_add=True)),
                ('hall', models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name='seat_allocations', to='accounts.examhall')),
                ('run', models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name='allocations', to='accounts.seatallocationrun')),
                ('student', models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name='seat_allocations', to='accounts.studentexamrecord')),
            ],
            options={
                'ordering': ['hall__name', 'seat_row', 'seat_column'],
            },
        ),
        migrations.AddConstraint(
            model_name='seatallocation',
            constraint=models.UniqueConstraint(fields=('student', 'exam_date', 'exam_session'), name='unique_student_allocation_per_exam_slot'),
        ),
        migrations.AddConstraint(
            model_name='seatallocation',
            constraint=models.UniqueConstraint(fields=('hall', 'exam_date', 'exam_session', 'seat_label'), name='unique_seat_per_hall_exam_slot'),
        ),
    ]
