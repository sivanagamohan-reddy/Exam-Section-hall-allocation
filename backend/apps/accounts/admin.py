from django.contrib import admin
from django.contrib.auth.admin import UserAdmin

from .models import CoordinatorPermissionConfig, RemovedStudentRecord, RemovedUser, StudentExamRecord, Subject, User


@admin.register(User)
class CustomUserAdmin(UserAdmin):
    fieldsets = UserAdmin.fieldsets + (
        ('Role', {'fields': ('role', 'assigned_hall')}),
    )
    add_fieldsets = UserAdmin.add_fieldsets + (
        ('Role', {'fields': ('role', 'assigned_hall')}),
    )
    list_display = ('username', 'email', 'role', 'assigned_hall', 'is_active', 'is_staff')
    list_filter = ('role', 'assigned_hall', 'is_active', 'is_staff')


@admin.register(RemovedUser)
class RemovedUserAdmin(admin.ModelAdmin):
    list_display = ('username', 'role', 'removed_at', 'removed_by', 'reason')
    list_filter = ('role', 'removed_at')
    search_fields = ('username', 'reason')


@admin.register(StudentExamRecord)
class StudentExamRecordAdmin(admin.ModelAdmin):
    list_display = (
        'student_id',
        'student_name',
        'department',
        'semester',
        'subject_code',
        'exam_date',
        'exam_session',
    )
    list_filter = ('department', 'semester', 'exam_session', 'exam_date')
    search_fields = ('student_id', 'student_name', 'subject_code', 'subject_name')


@admin.register(RemovedStudentRecord)
class RemovedStudentRecordAdmin(admin.ModelAdmin):
    list_display = (
        'student_id',
        'student_name',
        'department',
        'semester',
        'subject_code',
        'removed_at',
        'removed_by',
    )
    list_filter = ('department', 'semester', 'exam_session', 'removed_at')
    search_fields = ('student_id', 'student_name', 'subject_code', 'subject_name')


@admin.register(Subject)
class SubjectAdmin(admin.ModelAdmin):
    list_display = ('name', 'code', 'department', 'semester', 'created_at')
    list_filter = ('department', 'semester')
    search_fields = ('name', 'code')


@admin.register(CoordinatorPermissionConfig)
class CoordinatorPermissionConfigAdmin(admin.ModelAdmin):
    list_display = (
        'id',
        'can_access_students',
        'can_access_subjects',
        'can_access_halls',
        'can_access_seat_allocations',
        'can_access_view_reports',
        'can_access_notifications',
        'updated_at',
        'updated_by',
    )
