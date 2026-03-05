from django.contrib.auth.models import AbstractUser
from django.db import models


class User(AbstractUser):
    class Roles(models.TextChoices):
        EXAMINATION = 'examination', 'Examination'
        ACADEMIC_COORDINATOR = 'academic_coordinator', 'Academic Coordinator'
        INVIGILATOR = 'invigilator', 'Invigilator'
        STUDENT = 'student', 'Student'

    role = models.CharField(max_length=20, choices=Roles.choices)
    assigned_hall = models.ForeignKey(
        'ExamHall',
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name='assigned_invigilators',
    )

    def __str__(self) -> str:
        return f'{self.username} ({self.role})'


class RemovedUser(models.Model):
    username = models.CharField(max_length=150)
    role = models.CharField(max_length=20)
    removed_at = models.DateTimeField(auto_now_add=True)
    removed_by = models.ForeignKey(
        User,
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name='removed_users',
    )
    reason = models.CharField(max_length=255, blank=True)

    class Meta:
        ordering = ['-removed_at']

    def __str__(self) -> str:
        return f'{self.username} removed at {self.removed_at.isoformat()}'


class StudentExamRecord(models.Model):
    student_id = models.CharField(max_length=50, unique=True, db_index=True)
    student_name = models.CharField(max_length=150)
    email = models.EmailField(blank=True)
    department = models.CharField(max_length=100)
    semester = models.CharField(max_length=30)
    subject_code = models.CharField(max_length=30)
    subject_name = models.CharField(max_length=150)
    exam_date = models.DateField()
    exam_session = models.CharField(max_length=30)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ['student_id']

    def __str__(self) -> str:
        return f'{self.student_id} - {self.student_name}'


class RemovedStudentRecord(models.Model):
    student_id = models.CharField(max_length=50, db_index=True)
    student_name = models.CharField(max_length=150)
    email = models.EmailField(blank=True)
    department = models.CharField(max_length=100)
    semester = models.CharField(max_length=30)
    subject_code = models.CharField(max_length=30)
    subject_name = models.CharField(max_length=150)
    exam_date = models.DateField()
    exam_session = models.CharField(max_length=30)
    removed_at = models.DateTimeField(auto_now_add=True)
    removed_by = models.ForeignKey(
        User,
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name='removed_student_records',
    )

    class Meta:
        ordering = ['-removed_at']

    def __str__(self) -> str:
        return f'{self.student_id} removed at {self.removed_at.isoformat()}'


class Subject(models.Model):
    name = models.CharField(max_length=150)
    code = models.CharField(max_length=30, blank=True)
    department = models.CharField(max_length=100, blank=True)
    semester = models.CharField(max_length=30, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['name']
        constraints = [
            models.UniqueConstraint(
                fields=['name', 'department', 'semester'],
                name='unique_subject_per_dept_sem',
            ),
        ]

    def __str__(self) -> str:
        return self.name


class BuildingBlock(models.Model):
    name = models.CharField(max_length=100, unique=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['name']

    def __str__(self) -> str:
        return self.name


class BuildingFloor(models.Model):
    block = models.ForeignKey(BuildingBlock, on_delete=models.CASCADE, related_name='floors')
    name = models.CharField(max_length=100)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['name']
        constraints = [
            models.UniqueConstraint(
                fields=['block', 'name'],
                name='unique_floor_per_block',
            ),
        ]

    def __str__(self) -> str:
        return f'{self.block.name} - {self.name}'


class ExamHall(models.Model):
    floor = models.ForeignKey(BuildingFloor, on_delete=models.CASCADE, related_name='halls')
    name = models.CharField(max_length=100)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['name']
        constraints = [
            models.UniqueConstraint(
                fields=['floor', 'name'],
                name='unique_hall_per_floor',
            ),
        ]

    def __str__(self) -> str:
        return f'{self.floor} - {self.name}'


class HallLayout(models.Model):
    hall = models.OneToOneField(ExamHall, on_delete=models.CASCADE, related_name='layout')
    rows = models.PositiveIntegerField()
    columns = models.PositiveIntegerField()
    layout_json = models.JSONField(default=dict, blank=True)
    updated_by = models.ForeignKey(
        User,
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name='updated_hall_layouts',
    )
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ['hall__name']

    def __str__(self) -> str:
        return f'Layout {self.hall.name} ({self.rows}x{self.columns})'


class SeatAllocationRun(models.Model):
    exam_date = models.DateField()
    exam_session = models.CharField(max_length=30)
    selected_departments = models.JSONField(default=list, blank=True)
    selected_semesters = models.JSONField(default=list, blank=True)
    selected_subjects = models.JSONField(default=list, blank=True)
    selected_block_ids = models.JSONField(default=list, blank=True)
    selected_floor_ids = models.JSONField(default=list, blank=True)
    selected_hall_ids = models.JSONField(default=list, blank=True)
    total_candidates = models.PositiveIntegerField(default=0)
    total_capacity = models.PositiveIntegerField(default=0)
    allocated_count = models.PositiveIntegerField(default=0)
    unallocated_count = models.PositiveIntegerField(default=0)
    constraint_violations_count = models.PositiveIntegerField(default=0)
    unallocated_student_ids = models.JSONField(default=list, blank=True)
    executed_by = models.ForeignKey(
        User,
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name='seat_allocation_runs',
    )
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['-created_at']

    def __str__(self) -> str:
        return f'Allocation {self.exam_date} {self.exam_session} ({self.allocated_count}/{self.total_candidates})'


class SeatAllocation(models.Model):
    run = models.ForeignKey(SeatAllocationRun, on_delete=models.CASCADE, related_name='allocations')
    student = models.ForeignKey(StudentExamRecord, on_delete=models.CASCADE, related_name='seat_allocations')
    hall = models.ForeignKey(ExamHall, on_delete=models.CASCADE, related_name='seat_allocations')
    exam_date = models.DateField()
    exam_session = models.CharField(max_length=30)
    seat_row = models.CharField(max_length=3)
    seat_column = models.PositiveIntegerField()
    seat_label = models.CharField(max_length=10)
    subject_code = models.CharField(max_length=30, blank=True)
    constraint_violation = models.BooleanField(default=False)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['hall__name', 'seat_row', 'seat_column']
        constraints = [
            models.UniqueConstraint(
                fields=['student', 'exam_date', 'exam_session'],
                name='unique_student_allocation_per_exam_slot',
            ),
            models.UniqueConstraint(
                fields=['hall', 'exam_date', 'exam_session', 'seat_label'],
                name='unique_seat_per_hall_exam_slot',
            ),
        ]

    def __str__(self) -> str:
        return f'{self.student.student_id} -> {self.hall.name} {self.seat_label}'


class CoordinatorPermissionConfig(models.Model):
    # Singleton row storing coordinator feature access flags controlled by examination admin.
    can_access_students = models.BooleanField(default=True)
    can_access_subjects = models.BooleanField(default=True)
    can_access_halls = models.BooleanField(default=True)
    can_access_seat_allocations = models.BooleanField(default=True)
    can_access_view_reports = models.BooleanField(default=True)
    can_access_notifications = models.BooleanField(default=True)
    updated_by = models.ForeignKey(
        User,
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name='updated_coordinator_permissions',
    )
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        verbose_name = 'Coordinator Permission Config'
        verbose_name_plural = 'Coordinator Permission Config'

    @classmethod
    def get_solo(cls):
        obj, _ = cls.objects.get_or_create(id=1)
        return obj

    def __str__(self) -> str:
        return 'Coordinator Permissions'
