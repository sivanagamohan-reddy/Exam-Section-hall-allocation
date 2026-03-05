import logging
import random
from datetime import date, datetime
import csv
from io import StringIO
from collections import defaultdict
from urllib.parse import urlencode
from django.core.paginator import EmptyPage, Paginator
from django.conf import settings
from django.core.mail import EmailMultiAlternatives, get_connection
from django.core import signing
from django.core.signing import BadSignature, SignatureExpired
from smtplib import SMTPException

from django.http import HttpResponse
from django.utils.dateparse import parse_date
from django.utils import timezone

from django.contrib.auth import authenticate
from django.db import DatabaseError, transaction
from django.db.models import Q
from django.shortcuts import get_object_or_404
from rest_framework import permissions, status
from rest_framework.parsers import MultiPartParser
from rest_framework.response import Response
from rest_framework.throttling import AnonRateThrottle
from rest_framework.views import APIView
from rest_framework_simplejwt.tokens import RefreshToken
from openpyxl import Workbook, load_workbook
from openpyxl.styles import Alignment, Font

from .models import (
    BuildingBlock,
    BuildingFloor,
    ExamHall,
    HallLayout,
    RemovedStudentRecord,
    RemovedUser,
    SeatAllocation,
    SeatAllocationRun,
    CoordinatorPermissionConfig,
    StudentExamRecord,
    Subject,
    User,
)
from .security import MAX_ATTEMPTS, clear_failures, is_locked, register_failure
from .serializers import (
    BlockCreateSerializer,
    BlockSerializer,
    FloorCreateSerializer,
    FloorSerializer,
    FacultyHallAssignSerializer,
    FacultyHallUnassignSerializer,
    HallCreateSerializer,
    HallLayoutSaveSerializer,
    HallLayoutSerializer,
    HallSerializer,
    LoginSerializer,
    CoordinatorPermissionConfigSerializer,
    NotificationDispatchSerializer,
    SeatAllocationRequestSerializer,
    SeatAllocationRemoveSerializer,
    SeatAllocationRunSerializer,
    SeatAllocationSerializer,
    MeSerializer,
    RemovedStudentRecordSerializer,
    RemovedUserSerializer,
    SubjectCreateSerializer,
    SubjectSerializer,
    StudentRemoveSerializer,
    UserCreateSerializer,
    UserRemoveSerializer,
    UserSearchSerializer,
    UserUpdateSerializer,
)

security_logger = logging.getLogger('security')

STUDENT_TEMPLATE_HEADERS = [
    'Student ID',
    'Student Name',
    'Email',
    'Department',
    'Semester',
    'Subject Code',
    'Subject Name',
    'Exam Date',
    'Exam Session',
]

COLLEGE_TITLE = 'College Name: SVR ENGINEERING COLLEGE'


class LoginRateThrottle(AnonRateThrottle):
    rate = '10/min'


class LoginView(APIView):
    permission_classes = [permissions.AllowAny]
    throttle_classes = [LoginRateThrottle]

    def post(self, request):
        serializer = LoginSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        username = serializer.validated_data['username']
        password = serializer.validated_data['password']
        ip_address = request.META.get('HTTP_X_FORWARDED_FOR', request.META.get('REMOTE_ADDR', '0.0.0.0')).split(',')[0].strip()

        if is_locked(username, ip_address):
            return Response(
                {'detail': 'Too many failed attempts. Account is temporarily locked for 15 minutes.'},
                status=status.HTTP_429_TOO_MANY_REQUESTS,
            )

        user = authenticate(request=request, username=username, password=password)
        if user is None or not user.is_active:
            attempts = register_failure(username, ip_address)
            remaining = max(0, MAX_ATTEMPTS - attempts)
            security_logger.info('Failed login for username=%s ip=%s remaining=%s', username, ip_address, remaining)
            return Response(
                {'detail': 'Invalid username or password.', 'remaining_attempts': remaining},
                status=status.HTTP_401_UNAUTHORIZED,
            )

        clear_failures(username, ip_address)
        refresh = RefreshToken.for_user(user)
        full_name = user.get_full_name().strip() or user.username

        return Response(
            {
                'access': str(refresh.access_token),
                'refresh': str(refresh),
                'user': {
                    'username': user.username,
                    'full_name': full_name,
                    'role': user.role,
                },
            },
            status=status.HTTP_200_OK,
        )


class MeView(APIView):
    permission_classes = [permissions.IsAuthenticated]

    def get(self, request):
        serializer = MeSerializer(
            {
                'username': request.user.username,
                'role': request.user.role,
                'full_name': request.user.get_full_name().strip() or request.user.username,
            }
        )
        return Response(serializer.data, status=status.HTTP_200_OK)


class IsExaminationRole(permissions.BasePermission):
    message = 'Only examination role users are allowed.'

    def has_permission(self, request, view):
        return bool(request.user and request.user.is_authenticated and request.user.role == User.Roles.EXAMINATION)


class IsExaminationOrCoordinator(permissions.BasePermission):
    def has_permission(self, request, view):
        return bool(
            request.user
            and request.user.is_authenticated
            and request.user.role in (User.Roles.EXAMINATION, User.Roles.ACADEMIC_COORDINATOR)
        )


class _CoordinatorFeaturePermission(permissions.BasePermission):
    feature_field = ''
    message = 'You do not have access to this feature.'

    def has_permission(self, request, view):
        user = request.user
        if not user or not user.is_authenticated:
            return False
        if user.role == User.Roles.EXAMINATION:
            return True
        if user.role != User.Roles.ACADEMIC_COORDINATOR:
            return False
        if not self.feature_field:
            return False
        config = CoordinatorPermissionConfig.get_solo()
        return bool(getattr(config, self.feature_field, False))


class CanAccessStudentsFeature(_CoordinatorFeaturePermission):
    feature_field = 'can_access_students'


class CanAccessSubjectsFeature(_CoordinatorFeaturePermission):
    feature_field = 'can_access_subjects'


class CanAccessHallsFeature(_CoordinatorFeaturePermission):
    feature_field = 'can_access_halls'


class CanAccessSeatAllocationsFeature(_CoordinatorFeaturePermission):
    feature_field = 'can_access_seat_allocations'


class CanAccessViewReportsFeature(_CoordinatorFeaturePermission):
    feature_field = 'can_access_view_reports'


class CanAccessNotificationsFeature(_CoordinatorFeaturePermission):
    feature_field = 'can_access_notifications'


class IsInvigilatorRole(permissions.BasePermission):
    message = 'Only invigilator role users are allowed.'

    def has_permission(self, request, view):
        return bool(request.user and request.user.is_authenticated and request.user.role == User.Roles.INVIGILATOR)


class UserCreateView(APIView):
    permission_classes = [permissions.IsAuthenticated, IsExaminationRole]

    def post(self, request):
        serializer = UserCreateSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data

        user = User(username=data['username'], role=data['role'], is_active=True)
        user.set_password(data['password'])
        user.save()

        return Response(
            {
                'detail': 'User created successfully.',
                'user': UserSearchSerializer(user).data,
            },
            status=status.HTTP_201_CREATED,
        )


class UserSearchView(APIView):
    permission_classes = [permissions.IsAuthenticated, IsExaminationRole]

    def get(self, request):
        query = (request.query_params.get('query') or '').strip()
        if not query:
            return Response({'detail': 'Query is required.'}, status=status.HTTP_400_BAD_REQUEST)

        user = User.objects.filter(username__iexact=query).first()
        if user is None and query.isdigit():
            user = User.objects.filter(id=int(query)).first()

        if user is None:
            return Response({'detail': 'User not found.'}, status=status.HTTP_404_NOT_FOUND)

        return Response({'user': UserSearchSerializer(user).data}, status=status.HTTP_200_OK)


class UserUpdateView(APIView):
    permission_classes = [permissions.IsAuthenticated, IsExaminationRole]

    def patch(self, request, user_id: int):
        target_user = get_object_or_404(User, id=user_id)
        if target_user.id == request.user.id:
            return Response({'detail': 'You cannot update your own account here.'}, status=status.HTTP_400_BAD_REQUEST)

        serializer = UserUpdateSerializer(data=request.data, context={'target_user': target_user})
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data

        if 'password' in data:
            target_user.set_password(data['password'])
        if 'role' in data:
            target_user.role = data['role']
        target_user.save()

        return Response(
            {
                'detail': 'User updated successfully.',
                'user': UserSearchSerializer(target_user).data,
            },
            status=status.HTTP_200_OK,
        )


class UserRemoveView(APIView):
    permission_classes = [permissions.IsAuthenticated, IsExaminationRole]

    def post(self, request, user_id: int):
        target_user = get_object_or_404(User, id=user_id)
        if target_user.id == request.user.id:
            return Response({'detail': 'You cannot remove your own account.'}, status=status.HTTP_400_BAD_REQUEST)

        serializer = UserRemoveSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data

        if target_user.username.lower() != data['confirm_username'].strip().lower():
            return Response({'detail': 'Confirmation username does not match.'}, status=status.HTTP_400_BAD_REQUEST)

        with transaction.atomic():
            RemovedUser.objects.create(
                username=target_user.username,
                role=target_user.role,
                removed_by=request.user,
                reason=data.get('reason', ''),
            )
            target_user.delete()

        return Response({'detail': 'User removed successfully and moved to removed list.'}, status=status.HTTP_200_OK)


class RemovedUsersView(APIView):
    permission_classes = [permissions.IsAuthenticated, IsExaminationRole]

    def get(self, request):
        items = RemovedUser.objects.all()[:100]
        serializer = RemovedUserSerializer(items, many=True)
        return Response({'removed_users': serializer.data}, status=status.HTTP_200_OK)


class CoordinatorPermissionsView(APIView):
    permission_classes = [permissions.IsAuthenticated, IsExaminationOrCoordinator]

    def get(self, request):
        try:
            config = CoordinatorPermissionConfig.get_solo()
            serializer = CoordinatorPermissionConfigSerializer(config)
            return Response(serializer.data, status=status.HTTP_200_OK)
        except DatabaseError:
            return Response(
                {
                    'detail': 'Permissions storage is not initialized. Run database migrations and restart backend.',
                    'code': 'permissions_storage_not_ready',
                },
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )

    def patch(self, request):
        if request.user.role != User.Roles.EXAMINATION:
            return Response(
                {'detail': 'Only examination role users can update coordinator permissions.'},
                status=status.HTTP_403_FORBIDDEN,
            )
        try:
            config = CoordinatorPermissionConfig.get_solo()
            serializer = CoordinatorPermissionConfigSerializer(config, data=request.data, partial=True)
            serializer.is_valid(raise_exception=True)
            updated = serializer.save(updated_by=request.user)
            return Response(CoordinatorPermissionConfigSerializer(updated).data, status=status.HTTP_200_OK)
        except DatabaseError:
            return Response(
                {
                    'detail': 'Permissions storage is not initialized. Run database migrations and restart backend.',
                    'code': 'permissions_storage_not_ready',
                },
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )


class FacultyRegistryMetaView(APIView):
    permission_classes = [permissions.IsAuthenticated, IsExaminationRole]

    def get(self, request):
        _auto_clear_expired_invigilator_assignments()
        blocks = BuildingBlock.objects.all()
        floors = BuildingFloor.objects.select_related('block').all()
        halls = ExamHall.objects.select_related('floor', 'floor__block').all()
        assigned = (
            User.objects.filter(role=User.Roles.INVIGILATOR, assigned_hall__isnull=False)
            .select_related('assigned_hall', 'assigned_hall__floor', 'assigned_hall__floor__block')
            .order_by('username')
        )
        return Response(
            {
                'blocks': BlockSerializer(blocks, many=True).data,
                'floors': FloorSerializer(floors, many=True).data,
                'halls': HallSerializer(halls, many=True).data,
                'assignments': [
                    {
                        'username': user.username,
                        'role': user.role,
                        'hall_name': user.assigned_hall.name,
                        'hall_id': user.assigned_hall.id,
                        'floor_name': user.assigned_hall.floor.name,
                        'block_name': user.assigned_hall.floor.block.name,
                    }
                    for user in assigned
                ],
            },
            status=status.HTTP_200_OK,
        )


class FacultyAssignHallView(APIView):
    permission_classes = [permissions.IsAuthenticated, IsExaminationRole]

    def post(self, request):
        _auto_clear_expired_invigilator_assignments()
        serializer = FacultyHallAssignSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        target_user = serializer.validated_data['target_user']
        target_hall = serializer.validated_data['target_hall']

        target_user.assigned_hall = target_hall
        target_user.save(update_fields=['assigned_hall'])

        return Response(
            {
                'detail': 'Faculty hall assignment saved successfully.',
                'assignment': {
                    'username': target_user.username,
                    'role': target_user.role,
                    'hall_id': target_hall.id,
                    'hall_name': target_hall.name,
                    'floor_name': target_hall.floor.name,
                    'block_name': target_hall.floor.block.name,
                },
            },
            status=status.HTTP_200_OK,
        )


class FacultyUnassignHallView(APIView):
    permission_classes = [permissions.IsAuthenticated, IsExaminationRole]

    def post(self, request):
        serializer = FacultyHallUnassignSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        target_user = serializer.validated_data['target_user']

        target_user.assigned_hall = None
        target_user.save(update_fields=['assigned_hall'])

        return Response(
            {
                'detail': 'Faculty unassigned successfully.',
                'username': target_user.username,
            },
            status=status.HTTP_200_OK,
        )


class NotificationDispatchView(APIView):
    permission_classes = [permissions.IsAuthenticated, IsExaminationRole]

    def post(self, request):
        serializer = NotificationDispatchSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        payload = serializer.validated_data
        message = payload.get('message', '')
        send_email = payload.get('send_email', True)
        send_seat_update = payload.get('send_seat_update', False)

        latest_run = SeatAllocationRun.objects.order_by('-exam_date', '-created_at').first()
        if latest_run is None:
            return Response({'detail': 'No allocation run found. Initialize allocation before sending notifications.'}, status=status.HTTP_400_BAD_REQUEST)

        allocations = (
            latest_run.allocations
            .select_related('student', 'hall', 'hall__floor', 'hall__floor__block')
            .order_by('hall__floor__block__name', 'hall__floor__name', 'hall__name', 'seat_row', 'seat_column')
        )
        if not allocations.exists():
            return Response({'detail': 'No allocated students found in latest run.'}, status=status.HTTP_400_BAD_REQUEST)

        if not send_email:
            return Response(
                {
                    'detail': 'Seat update selected. Email channel disabled, so no external dispatch was performed.',
                    'sent_count': 0,
                    'skipped_missing_email': 0,
                    'faculty_sent_count': 0,
                    'faculty_skipped_missing_email': 0,
                },
                status=status.HTTP_200_OK,
            )

        from_email = getattr(settings, 'DEFAULT_FROM_EMAIL', 'no-reply@exam-portal.local')
        subject = f'Exam Seat Notification | {latest_run.exam_date} | {latest_run.exam_session}'

        messages = []
        skipped_missing_email = 0
        missing_student_ids = []
        faculty_sent_candidates = 0
        faculty_skipped_missing_email = 0

        for allocation in allocations:
            student = allocation.student
            email = (student.email or '').strip()
            if not email:
                skipped_missing_email += 1
                missing_student_ids.append(student.student_id)
                continue

            extra_note_html = f'<p style="margin:12px 0 0 0;color:#334155;">{self._escape_html(message)}</p>' if message else ''
            seat_html = ''
            if send_seat_update:
                seat_html = f"""
                <tr><td style="padding:8px 0;color:#64748b;">Block</td><td style="padding:8px 0;color:#0f172a;font-weight:600;">{self._escape_html(allocation.hall.floor.block.name)}</td></tr>
                <tr><td style="padding:8px 0;color:#64748b;">Floor</td><td style="padding:8px 0;color:#0f172a;font-weight:600;">{self._escape_html(allocation.hall.floor.name)}</td></tr>
                <tr><td style="padding:8px 0;color:#64748b;">Hall</td><td style="padding:8px 0;color:#0f172a;font-weight:600;">{self._escape_html(allocation.hall.name)}</td></tr>
                <tr><td style="padding:8px 0;color:#64748b;">Seat</td><td style="padding:8px 0;color:#0f172a;font-weight:600;">{self._escape_html(allocation.seat_label)}</td></tr>
                """

            html = f"""
            <html>
              <body style="font-family:Arial,Helvetica,sans-serif;background:#f8fafc;padding:24px;">
                <div style="max-width:640px;margin:0 auto;background:#ffffff;border:1px solid #e2e8f0;border-radius:12px;padding:24px;">
                  <h2 style="margin:0 0 8px 0;color:#0f172a;">Exam Notification</h2>
                  <p style="margin:0 0 16px 0;color:#475569;">Dear {self._escape_html(student.student_name)},</p>
                  <p style="margin:0 0 14px 0;color:#334155;">
                    This is an official exam communication for your upcoming examination.
                  </p>
                  <table style="width:100%;border-collapse:collapse;border:1px solid #e2e8f0;border-radius:8px;">
                    <tbody>
                      <tr><td style="padding:8px 0;color:#64748b;">Exam Date</td><td style="padding:8px 0;color:#0f172a;font-weight:600;">{latest_run.exam_date}</td></tr>
                      <tr><td style="padding:8px 0;color:#64748b;">Session</td><td style="padding:8px 0;color:#0f172a;font-weight:600;">{self._escape_html(latest_run.exam_session)}</td></tr>
                      {seat_html}
                    </tbody>
                  </table>
                  {extra_note_html}
                  <p style="margin:18px 0 0 0;color:#475569;">Regards,<br/>Examination Cell</p>
                </div>
              </body>
            </html>
            """
            text = (
                f'Exam Notification\n'
                f'Dear {student.student_name},\n'
                f'Exam Date: {latest_run.exam_date}\n'
                f'Session: {latest_run.exam_session}\n'
                + (
                    f'Block: {allocation.hall.floor.block.name}\n'
                    f'Floor: {allocation.hall.floor.name}\n'
                    f'Hall: {allocation.hall.name}\n'
                    f'Seat: {allocation.seat_label}\n'
                    if send_seat_update else ''
                )
                + (f'\nMessage: {message}\n' if message else '')
                + '\nRegards,\nExamination Cell'
            )
            mail = EmailMultiAlternatives(subject=subject, body=text, from_email=from_email, to=[email])
            mail.attach_alternative(html, 'text/html')
            messages.append(mail)

        allocations_by_hall = defaultdict(list)
        for allocation in allocations:
            allocations_by_hall[allocation.hall_id].append(allocation)

        assigned_faculty = (
            User.objects.filter(role=User.Roles.INVIGILATOR, assigned_hall_id__in=allocations_by_hall.keys())
            .select_related('assigned_hall', 'assigned_hall__floor', 'assigned_hall__floor__block')
            .order_by('username')
        )
        for faculty in assigned_faculty:
            email = (faculty.email or '').strip()
            if not email:
                faculty_skipped_missing_email += 1
                continue
            hall = faculty.assigned_hall
            if hall is None:
                continue
            hall_allocations = allocations_by_hall.get(hall.id, [])
            total_students = len(hall_allocations)
            student_download_url = self._build_faculty_download_url(
                request=request,
                run_id=latest_run.id,
                hall_id=hall.id,
                kind='students',
            )
            layout_download_url = self._build_faculty_download_url(
                request=request,
                run_id=latest_run.id,
                hall_id=hall.id,
                kind='layout',
            )

            faculty_subject = f'Hall Assignment Brief | {latest_run.exam_date} | {latest_run.exam_session}'
            faculty_html = f"""
            <html>
              <body style="font-family:Arial,Helvetica,sans-serif;background:#f8fafc;padding:24px;">
                <div style="max-width:680px;margin:0 auto;background:#ffffff;border:1px solid #e2e8f0;border-radius:12px;padding:24px;">
                  <h2 style="margin:0 0 8px 0;color:#0f172a;">Invigilator Assignment Brief</h2>
                  <p style="margin:0 0 14px 0;color:#334155;">Dear {self._escape_html(faculty.get_full_name().strip() or faculty.username)},</p>
                  <p style="margin:0 0 16px 0;color:#475569;">Your hall assignment details for the upcoming examination are listed below.</p>
                  <table style="width:100%;border-collapse:collapse;border:1px solid #e2e8f0;border-radius:8px;">
                    <tbody>
                      <tr><td style="padding:8px 0;color:#64748b;">Exam Date</td><td style="padding:8px 0;color:#0f172a;font-weight:600;">{latest_run.exam_date}</td></tr>
                      <tr><td style="padding:8px 0;color:#64748b;">Session</td><td style="padding:8px 0;color:#0f172a;font-weight:600;">{self._escape_html(latest_run.exam_session)}</td></tr>
                      <tr><td style="padding:8px 0;color:#64748b;">Block</td><td style="padding:8px 0;color:#0f172a;font-weight:600;">{self._escape_html(hall.floor.block.name)}</td></tr>
                      <tr><td style="padding:8px 0;color:#64748b;">Floor</td><td style="padding:8px 0;color:#0f172a;font-weight:600;">{self._escape_html(hall.floor.name)}</td></tr>
                      <tr><td style="padding:8px 0;color:#64748b;">Hall</td><td style="padding:8px 0;color:#0f172a;font-weight:600;">{self._escape_html(hall.name)}</td></tr>
                      <tr><td style="padding:8px 0;color:#64748b;">Total Allocated Students</td><td style="padding:8px 0;color:#0f172a;font-weight:600;">{total_students}</td></tr>
                    </tbody>
                  </table>
                  <div style="margin-top:18px;display:flex;gap:10px;flex-wrap:wrap;">
                    <a href="{student_download_url}" style="text-decoration:none;background:#1d4ed8;color:#ffffff;padding:10px 14px;border-radius:8px;font-weight:600;">Download Student List</a>
                    <a href="{layout_download_url}" style="text-decoration:none;background:#0f172a;color:#ffffff;padding:10px 14px;border-radius:8px;font-weight:600;">Download Seat Layout</a>
                  </div>
                  <p style="margin:18px 0 0 0;color:#475569;">Regards,<br/>Examination Cell</p>
                </div>
              </body>
            </html>
            """
            faculty_text = (
                f'Invigilator Assignment Brief\n'
                f'Exam Date: {latest_run.exam_date}\n'
                f'Session: {latest_run.exam_session}\n'
                f'Block: {hall.floor.block.name}\n'
                f'Floor: {hall.floor.name}\n'
                f'Hall: {hall.name}\n'
                f'Total Allocated Students: {total_students}\n'
                f'Student List Download: {student_download_url}\n'
                f'Seat Layout Download: {layout_download_url}\n'
            )
            faculty_mail = EmailMultiAlternatives(
                subject=faculty_subject,
                body=faculty_text,
                from_email=from_email,
                to=[email],
            )
            faculty_mail.attach_alternative(faculty_html, 'text/html')
            messages.append(faculty_mail)
            faculty_sent_candidates += 1

        if not messages:
            return Response(
                {
                    'detail': 'No recipient emails found in allocated students.',
                    'sent_count': 0,
                    'skipped_missing_email': skipped_missing_email,
                    'missing_student_ids': missing_student_ids[:200],
                    'faculty_sent_count': 0,
                    'faculty_skipped_missing_email': faculty_skipped_missing_email,
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        try:
            connection = get_connection(fail_silently=False)
            sent = connection.send_messages(messages) or 0
        except SMTPException as exc:
            return Response(
                {
                    'detail': f'Email dispatch failed at SMTP layer: {str(exc)}',
                    'sent_count': 0,
                    'skipped_missing_email': skipped_missing_email,
                    'missing_student_ids': missing_student_ids[:200],
                    'faculty_sent_count': 0,
                    'faculty_skipped_missing_email': faculty_skipped_missing_email,
                },
                status=status.HTTP_502_BAD_GATEWAY,
            )
        except Exception as exc:
            return Response(
                {
                    'detail': f'Email dispatch failed: {str(exc)}',
                    'sent_count': 0,
                    'skipped_missing_email': skipped_missing_email,
                    'missing_student_ids': missing_student_ids[:200],
                    'faculty_sent_count': 0,
                    'faculty_skipped_missing_email': faculty_skipped_missing_email,
                },
                status=status.HTTP_500_INTERNAL_SERVER_ERROR,
            )
        if sent <= 0:
            return Response(
                {
                    'detail': 'No emails were delivered. Verify SMTP credentials and recipient addresses.',
                    'sent_count': 0,
                    'skipped_missing_email': skipped_missing_email,
                    'missing_student_ids': missing_student_ids[:200],
                    'faculty_sent_count': 0,
                    'faculty_skipped_missing_email': faculty_skipped_missing_email,
                },
                status=status.HTTP_502_BAD_GATEWAY,
            )
        detail = 'Notifications sent successfully.'
        if skipped_missing_email > 0:
            detail = f'Notifications sent with partial delivery. Missing emails for {skipped_missing_email} students.'
        return Response(
            {
                'detail': detail,
                'sent_count': sent,
                'skipped_missing_email': skipped_missing_email,
                'missing_student_ids': missing_student_ids[:200],
                'run_id': latest_run.id,
                'faculty_sent_count': faculty_sent_candidates,
                'faculty_skipped_missing_email': faculty_skipped_missing_email,
            },
            status=status.HTTP_200_OK,
        )

    def _escape_html(self, value: str) -> str:
        return (
            str(value)
            .replace('&', '&amp;')
            .replace('<', '&lt;')
            .replace('>', '&gt;')
            .replace('"', '&quot;')
            .replace("'", '&#39;')
        )

    def _build_faculty_download_url(self, request, run_id: int, hall_id: int, kind: str) -> str:
        token = signing.dumps(
            {'run_id': run_id, 'hall_id': hall_id, 'kind': kind},
            salt='faculty-mail-download',
        )
        query = urlencode({'token': token})
        return request.build_absolute_uri(f'/api/auth/faculty-mail-download/?{query}')


class HallMetaView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessHallsFeature]

    def get(self, request):
        blocks = BuildingBlock.objects.all()
        floors = BuildingFloor.objects.select_related('block').all()
        halls = ExamHall.objects.select_related('floor', 'floor__block').all()
        layouts = HallLayout.objects.select_related('hall').all()

        return Response(
            {
                'blocks': BlockSerializer(blocks, many=True).data,
                'floors': FloorSerializer(floors, many=True).data,
                'halls': HallSerializer(halls, many=True).data,
                'layouts': HallLayoutSerializer(layouts, many=True).data,
            },
            status=status.HTTP_200_OK,
        )


class HallBlockCreateView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessHallsFeature]

    def post(self, request):
        serializer = BlockCreateSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        block = BuildingBlock.objects.create(name=serializer.validated_data['name'])
        return Response(
            {'detail': 'Block created successfully.', 'block': BlockSerializer(block).data},
            status=status.HTTP_201_CREATED,
        )


class HallFloorCreateView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessHallsFeature]

    def post(self, request):
        serializer = FloorCreateSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        floor = BuildingFloor.objects.create(
            block=serializer.validated_data['block'],
            name=serializer.validated_data['name'],
        )
        return Response(
            {'detail': 'Floor created successfully.', 'floor': FloorSerializer(floor).data},
            status=status.HTTP_201_CREATED,
        )


class HallCreateView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessHallsFeature]

    def post(self, request):
        serializer = HallCreateSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        hall = ExamHall.objects.create(
            floor=serializer.validated_data['floor'],
            name=serializer.validated_data['name'],
        )
        return Response(
            {'detail': 'Hall created successfully.', 'hall': HallSerializer(hall).data},
            status=status.HTTP_201_CREATED,
        )


class HallLayoutSaveView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessHallsFeature]

    def post(self, request):
        serializer = HallLayoutSaveSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)

        hall = get_object_or_404(ExamHall, id=serializer.validated_data['hall_id'])
        rows = serializer.validated_data['rows']
        columns = serializer.validated_data['columns']
        layout_json = {
            'rows': rows,
            'columns': columns,
            'seats': [f'{r}-{c}' for r in range(1, rows + 1) for c in range(1, columns + 1)],
        }

        layout, _ = HallLayout.objects.update_or_create(
            hall=hall,
            defaults={
                'rows': rows,
                'columns': columns,
                'layout_json': layout_json,
                'updated_by': request.user,
            },
        )
        return Response(
            {'detail': 'Hall layout saved successfully.', 'layout': HallLayoutSerializer(layout).data},
            status=status.HTTP_200_OK,
        )


class HallDeleteView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessHallsFeature]

    def delete(self, request, hall_id: int):
        hall = get_object_or_404(ExamHall, id=hall_id)
        hall.delete()
        return Response({'detail': 'Hall removed successfully.'}, status=status.HTTP_200_OK)


class HallFloorDeleteView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessHallsFeature]

    def delete(self, request, floor_id: int):
        floor = get_object_or_404(BuildingFloor, id=floor_id)
        if floor.halls.exists():
            return Response(
                {'detail': 'Cannot remove floor with halls. Remove halls first.'},
                status=status.HTTP_400_BAD_REQUEST,
            )
        floor.delete()
        return Response({'detail': 'Floor removed successfully.'}, status=status.HTTP_200_OK)


class HallBlockDeleteView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessHallsFeature]

    def delete(self, request, block_id: int):
        block = get_object_or_404(BuildingBlock, id=block_id)
        if block.floors.exists():
            return Response(
                {'detail': 'Cannot remove block with floors. Remove floors first.'},
                status=status.HTTP_400_BAD_REQUEST,
            )
        block.delete()
        return Response({'detail': 'Block removed successfully.'}, status=status.HTTP_200_OK)


class StudentTemplateDownloadView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessStudentsFeature]

    def get(self, request):
        workbook = Workbook()
        sheet = workbook.active
        sheet.title = 'Student Template'

        sheet.merge_cells(start_row=1, start_column=1, end_row=1, end_column=len(STUDENT_TEMPLATE_HEADERS))
        sheet.cell(row=1, column=1, value=COLLEGE_TITLE)
        sheet.cell(row=1, column=1).font = Font(bold=True, size=12)
        sheet.cell(row=1, column=1).alignment = Alignment(horizontal='left')

        for idx, header in enumerate(STUDENT_TEMPLATE_HEADERS, start=1):
            cell = sheet.cell(row=2, column=idx, value=header)
            cell.font = Font(bold=True)
            sheet.column_dimensions[cell.column_letter].width = max(18, len(header) + 2)

        response = HttpResponse(
            content_type='application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
        )
        response['Content-Disposition'] = 'attachment; filename="student_template.xlsx"'
        workbook.save(response)
        return response


class StudentExcelImportView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessStudentsFeature]
    parser_classes = [MultiPartParser]

    def post(self, request):
        upload = request.FILES.get('file')
        if upload is None:
            return Response({'detail': 'Excel file is required in "file" field.'}, status=status.HTTP_400_BAD_REQUEST)

        if not upload.name.lower().endswith('.xlsx'):
            return Response({'detail': 'Only .xlsx files are allowed.'}, status=status.HTTP_400_BAD_REQUEST)

        if upload.size > 5 * 1024 * 1024:
            return Response({'detail': 'File size cannot exceed 5 MB.'}, status=status.HTTP_400_BAD_REQUEST)

        try:
            workbook = load_workbook(upload, data_only=True)
        except Exception:
            return Response({'detail': 'Invalid Excel file.'}, status=status.HTTP_400_BAD_REQUEST)

        sheet = workbook.active
        received_headers = [
            str(sheet.cell(row=2, column=i).value or '').strip()
            for i in range(1, len(STUDENT_TEMPLATE_HEADERS) + 1)
        ]
        if received_headers != STUDENT_TEMPLATE_HEADERS:
            return Response(
                {
                    'detail': 'Template headers do not match required format. Use downloaded template only.',
                    'expected_headers': STUDENT_TEMPLATE_HEADERS,
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        if sheet.max_row < 3:
            return Response({'detail': 'No student rows found in uploaded file.'}, status=status.HTTP_400_BAD_REQUEST)

        if sheet.max_row - 2 > 10000:
            return Response({'detail': 'Maximum 10,000 rows per upload allowed.'}, status=status.HTTP_400_BAD_REQUEST)

        created_count = 0
        updated_count = 0
        skipped_count = 0
        skipped_ids = []
        invalid_rows = []
        selected_defaults = self._get_selected_defaults(request)

        for row_idx in range(3, sheet.max_row + 1):
            row_data = [sheet.cell(row=row_idx, column=i).value for i in range(1, len(STUDENT_TEMPLATE_HEADERS) + 1)]
            if all(v in (None, '') for v in row_data):
                continue

            parsed = self._parse_row(row_data, row_idx, selected_defaults)
            if parsed['error']:
                invalid_rows.append({'row': row_idx, 'error': parsed['error']})
                continue

            payload = parsed['payload']
            student_id = payload['student_id']
            existing = StudentExamRecord.objects.filter(student_id=student_id).first()

            if existing is None:
                StudentExamRecord.objects.create(**payload)
                created_count += 1
                continue

            if self._is_same(existing, payload):
                skipped_count += 1
                skipped_ids.append(student_id)
                continue

            for key, value in payload.items():
                setattr(existing, key, value)
            existing.save()
            updated_count += 1

        return Response(
            {
                'detail': 'Student import completed.',
                'created_count': created_count,
                'updated_count': updated_count,
                'skipped_count': skipped_count,
                'skipped_student_ids': skipped_ids,
                'invalid_rows': invalid_rows,
            },
            status=status.HTTP_200_OK,
        )

    def _parse_row(self, row_data, row_idx: int, selected_defaults: dict):
        student_id = str(row_data[0] or '').strip()
        student_name = str(row_data[1] or '').strip()
        email = str(row_data[2] or '').strip()
        department = str(row_data[3] or '').strip() or selected_defaults['department']
        semester = str(row_data[4] or '').strip() or selected_defaults['semester']
        subject_code = str(row_data[5] or '').strip() or selected_defaults['subject_code']
        subject_name = str(row_data[6] or '').strip() or selected_defaults['subject_name']
        raw_exam_date = row_data[7] or selected_defaults['exam_date']
        exam_session = str(row_data[8] or '').strip() or selected_defaults['exam_session']

        required = {
            'Student ID': student_id,
            'Student Name': student_name,
            'Subject Name': subject_name,
            'Exam Session': exam_session,
        }
        missing = [k for k, v in required.items() if not v]
        if missing:
            return {'payload': None, 'error': f'Missing required values: {", ".join(missing)}'}

        exam_date = self._normalize_date(raw_exam_date)
        if exam_date is None:
            return {'payload': None, 'error': 'Exam Date must be a valid date (YYYY-MM-DD).'} 

        return {
            'payload': {
                'student_id': student_id,
                'student_name': student_name,
                'email': email,
                'department': department,
                'semester': semester,
                'subject_code': subject_code,
                'subject_name': subject_name,
                'exam_date': exam_date,
                'exam_session': exam_session,
            },
            'error': None,
        }

    def _get_selected_defaults(self, request):
        department = self._normalized_optional(request.data.get('selected_department'))
        semester = self._normalized_optional(request.data.get('selected_semester'))
        subject_name = self._normalized_optional(request.data.get('selected_subject_name'))
        subject_code = self._normalized_optional(request.data.get('selected_subject_code'))
        exam_session = self._normalized_optional(request.data.get('selected_exam_session'))
        exam_date_text = self._normalized_optional(request.data.get('selected_exam_date'))
        exam_date = self._normalize_date(exam_date_text) if exam_date_text else None

        return {
            'department': department,
            'semester': semester,
            'subject_code': subject_code,
            'subject_name': subject_name,
            'exam_session': exam_session,
            'exam_date': exam_date,
        }

    def _normalized_optional(self, value):
        normalized = str(value or '').strip()
        if not normalized or normalized.lower() == 'none':
            return ''
        return normalized

    def _normalize_date(self, value):
        if isinstance(value, datetime):
            return value.date()
        if isinstance(value, date):
            return value
        as_str = str(value or '').strip()
        if not as_str:
            return None
        return parse_date(as_str)

    def _is_same(self, obj: StudentExamRecord, payload: dict) -> bool:
        return (
            obj.student_name == payload['student_name']
            and obj.email == payload['email']
            and obj.department == payload['department']
            and obj.semester == payload['semester']
            and obj.subject_code == payload['subject_code']
            and obj.subject_name == payload['subject_name']
            and obj.exam_date == payload['exam_date']
            and obj.exam_session == payload['exam_session']
        )


class StudentRemoveView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessStudentsFeature]

    def post(self, request):
        serializer = StudentRemoveSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        student_id = data['student_id'].strip()

        target = StudentExamRecord.objects.filter(student_id=student_id).first()
        if target is None:
            return Response({'detail': 'Student ID not found.'}, status=status.HTTP_404_NOT_FOUND)

        with transaction.atomic():
            RemovedStudentRecord.objects.create(
                student_id=target.student_id,
                student_name=target.student_name,
                email=target.email,
                department=target.department,
                semester=target.semester,
                subject_code=target.subject_code,
                subject_name=target.subject_name,
                exam_date=target.exam_date,
                exam_session=target.exam_session,
                removed_by=request.user,
            )
            target.delete()

        return Response({'detail': 'Student removed and added to audit list.'}, status=status.HTTP_200_OK)


class RemovedStudentsView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessStudentsFeature]

    def get(self, request):
        items = RemovedStudentRecord.objects.all()[:200]
        serializer = RemovedStudentRecordSerializer(items, many=True)
        return Response({'removed_students': serializer.data}, status=status.HTTP_200_OK)


class StudentRevokeView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessStudentsFeature]

    def post(self, request, removed_id: int):
        removed = get_object_or_404(RemovedStudentRecord, id=removed_id)

        with transaction.atomic():
            existing = StudentExamRecord.objects.filter(student_id=removed.student_id).first()
            payload = {
                'student_name': removed.student_name,
                'email': removed.email,
                'department': removed.department,
                'semester': removed.semester,
                'subject_code': removed.subject_code,
                'subject_name': removed.subject_name,
                'exam_date': removed.exam_date,
                'exam_session': removed.exam_session,
            }

            if existing is None:
                StudentExamRecord.objects.create(
                    student_id=removed.student_id,
                    **payload,
                )
            else:
                for key, value in payload.items():
                    setattr(existing, key, value)
                existing.save()

            removed.delete()

        return Response({'detail': 'Student record revoked and restored successfully.'}, status=status.HTTP_200_OK)


class SubjectListCreateView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessSubjectsFeature]

    def get(self, request):
        department = self._normalized_filter(request.query_params.get('department'))
        semester = self._normalized_filter(request.query_params.get('semester'))
        include_all = (request.query_params.get('all') or '').strip().lower() == 'true'

        subjects = Subject.objects.all()
        if not include_all:
            if department and semester:
                subjects = subjects.filter(
                    department__iexact=department,
                    semester__iexact=semester,
                )
            elif not department and not semester:
                subjects = subjects.filter(department='', semester='')
            else:
                subjects = subjects.none()

        serializer = SubjectSerializer(subjects, many=True)
        return Response({'subjects': serializer.data}, status=status.HTTP_200_OK)

    def post(self, request):
        serializer = SubjectCreateSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        subject = Subject.objects.create(
            name=data['name'].strip(),
            code=(data.get('code') or '').strip(),
            department=(data.get('department') or '').strip(),
            semester=(data.get('semester') or '').strip(),
        )
        return Response(
            {
                'detail': 'Subject created successfully.',
                'subject': SubjectSerializer(subject).data,
            },
            status=status.HTTP_201_CREATED,
        )

    def _normalized_filter(self, value):
        normalized = str(value or '').strip()
        if not normalized or normalized.lower() == 'none':
            return ''
        return normalized


class SubjectDeleteView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessSubjectsFeature]

    def delete(self, request, subject_id: int):
        subject = get_object_or_404(Subject, id=subject_id)
        subject.delete()
        return Response({'detail': 'Subject removed successfully.'}, status=status.HTTP_200_OK)


class StudentRegistryExportView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessStudentsFeature]

    def get(self, request):
        export_format = (
            request.query_params.get('file_type')
            or request.query_params.get('export_type')
            or request.query_params.get('export_format')
            or 'excel'
        ).strip().lower()
        queryset = StudentExamRecord.objects.all()

        department = self._normalized_optional(request.query_params.get('department'))
        semester = self._normalized_optional(request.query_params.get('semester'))
        subject_name = self._normalized_optional(request.query_params.get('subject_name'))
        exam_session = self._normalized_optional(request.query_params.get('exam_session'))
        exam_date_text = self._normalized_optional(request.query_params.get('exam_date'))
        exam_date = self._normalize_date(exam_date_text) if exam_date_text else None

        if department:
            queryset = queryset.filter(department__iexact=department)
        if semester:
            queryset = queryset.filter(semester__icontains=semester)
        if subject_name:
            queryset = queryset.filter(subject_name__icontains=subject_name)
        if exam_session:
            queryset = queryset.filter(exam_session__icontains=exam_session)
        if exam_date:
            queryset = queryset.filter(exam_date=exam_date)

        rows = list(queryset.order_by('student_id').values_list(
            'student_id',
            'student_name',
            'email',
            'department',
            'semester',
            'subject_code',
            'subject_name',
            'exam_date',
            'exam_session',
        ))

        if export_format == 'csv':
            return self._export_csv(rows)
        return self._export_excel(rows)

    def _export_csv(self, rows):
        output = StringIO()
        writer = csv.writer(output)
        writer.writerow(STUDENT_TEMPLATE_HEADERS)
        for row in rows:
            writer.writerow(row)

        response = HttpResponse(output.getvalue(), content_type='text/csv')
        response['Content-Disposition'] = 'attachment; filename="students_registry.csv"'
        return response

    def _export_excel(self, rows):
        workbook = Workbook()
        sheet = workbook.active
        sheet.title = 'Students Registry'

        for idx, header in enumerate(STUDENT_TEMPLATE_HEADERS, start=1):
            cell = sheet.cell(row=1, column=idx, value=header)
            cell.font = Font(bold=True)
            sheet.column_dimensions[cell.column_letter].width = max(18, len(header) + 2)

        for row_idx, row in enumerate(rows, start=2):
            for col_idx, value in enumerate(row, start=1):
                sheet.cell(row=row_idx, column=col_idx, value=value)

        response = HttpResponse(
            content_type='application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
        )
        response['Content-Disposition'] = 'attachment; filename="students_registry.xlsx"'
        workbook.save(response)
        return response

    def _normalized_optional(self, value):
        normalized = str(value or '').strip()
        if not normalized or normalized.lower() == 'none':
            return ''
        return normalized

    def _normalize_date(self, value):
        if isinstance(value, datetime):
            return value.date()
        if isinstance(value, date):
            return value
        as_str = str(value or '').strip()
        if not as_str:
            return None
        parsed = parse_date(as_str)
        if parsed:
            return parsed
        for fmt in ('%d/%m/%Y', '%m/%d/%Y', '%d-%m-%Y', '%m-%d-%Y'):
            try:
                return datetime.strptime(as_str, fmt).date()
            except ValueError:
                continue
        return None


class StudentRegistryListView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessStudentsFeature]

    def get(self, request):
        queryset = StudentExamRecord.objects.all()

        department = self._normalized_optional(request.query_params.get('department'))
        semester = self._normalized_optional(request.query_params.get('semester'))
        subject_name = self._normalized_optional(request.query_params.get('subject_name'))
        exam_session = self._normalized_optional(request.query_params.get('exam_session'))
        exam_date_text = self._normalized_optional(request.query_params.get('exam_date'))
        search = self._normalized_optional(request.query_params.get('search'))
        exam_date = self._normalize_date(exam_date_text) if exam_date_text else None

        if department:
            queryset = queryset.filter(department__iexact=department)
        if semester:
            queryset = queryset.filter(semester__icontains=semester)
        if subject_name:
            queryset = queryset.filter(subject_name__icontains=subject_name)
        if exam_session:
            queryset = queryset.filter(exam_session__icontains=exam_session)
        if exam_date:
            queryset = queryset.filter(exam_date=exam_date)
        if search:
            queryset = queryset.filter(Q(student_id__icontains=search) | Q(student_name__icontains=search))

        items = list(
            queryset.order_by('student_id').values(
                'id',
                'student_id',
                'student_name',
                'email',
                'department',
                'semester',
                'subject_code',
                'subject_name',
                'exam_date',
                'exam_session',
            )[:2000]
        )
        return Response({'students': items}, status=status.HTTP_200_OK)

    def _normalized_optional(self, value):
        normalized = str(value or '').strip()
        if not normalized or normalized.lower() == 'none':
            return ''
        return normalized

    def _normalize_date(self, value):
        if isinstance(value, datetime):
            return value.date()
        if isinstance(value, date):
            return value
        as_str = str(value or '').strip()
        if not as_str:
            return None
        parsed = parse_date(as_str)
        if parsed:
            return parsed
        for fmt in ('%d/%m/%Y', '%m/%d/%Y', '%d-%m-%Y', '%m-%d-%Y'):
            try:
                return datetime.strptime(as_str, fmt).date()
            except ValueError:
                continue
        return None


class SeatAllocationPreviewView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessSeatAllocationsFeature]

    def post(self, request):
        serializer = SeatAllocationRequestSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data

        context = _SeatAllocationEngineContext(data)
        computed = context.compute()
        return Response(computed.preview_payload(), status=status.HTTP_200_OK)


class SeatAllocationInitializeView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessSeatAllocationsFeature]

    def post(self, request):
        serializer = SeatAllocationRequestSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data

        context = _SeatAllocationEngineContext(data)
        computed = context.compute()

        if computed.unallocated_count > 0 and not data.get('proceed', False):
            payload = computed.preview_payload()
            payload['detail'] = 'Insufficient seats for all selected students. Confirm proceed to allocate available seats.'
            payload['requires_proceed'] = True
            return Response(payload, status=status.HTTP_200_OK)

        with transaction.atomic():
            run = SeatAllocationRun.objects.create(
                exam_date=data['exam_date'],
                exam_session=data['exam_session'],
                selected_departments=data['departments'],
                selected_semesters=data['semesters'],
                selected_subjects=data['subjects'],
                selected_block_ids=data['block_ids'],
                selected_floor_ids=data['floor_ids'],
                selected_hall_ids=data['hall_ids'],
                total_candidates=computed.total_candidates,
                total_capacity=computed.total_capacity,
                allocated_count=computed.allocated_count,
                unallocated_count=computed.unallocated_count,
                constraint_violations_count=len(computed.constraint_violations),
                unallocated_student_ids=[s.student_id for s in computed.unallocated_students],
                executed_by=request.user,
            )

            alloc_rows = []
            for a in computed.allocations:
                alloc_rows.append(
                    SeatAllocation(
                        run=run,
                        student=a['student'],
                        hall=a['hall'],
                        exam_date=data['exam_date'],
                        exam_session=data['exam_session'],
                        seat_row=a['seat_row'],
                        seat_column=a['seat_column'],
                        seat_label=a['seat_label'],
                        subject_code=a['subject_code'],
                        constraint_violation=a['constraint_violation'],
                    )
                )
            SeatAllocation.objects.bulk_create(alloc_rows, batch_size=1000)

        run_payload = SeatAllocationRunSerializer(run).data
        return Response(
            {
                'detail': 'Seat allocation completed successfully.',
                'requires_proceed': False,
                'run': run_payload,
                'allocated': SeatAllocationSerializer(run.allocations.select_related('student', 'hall'), many=True).data,
                'unallocated_students': [
                    {
                        'student_id': s.student_id,
                        'student_name': s.student_name,
                        'subject_code': s.subject_code,
                    }
                    for s in computed.unallocated_students
                ],
                'constraint_violations': computed.constraint_violations,
                'downloads': {
                    'allocated_layout_pdf': f'/api/auth/seat-allocation/runs/{run.id}/allocated-layout.pdf',
                    'unallocated_csv': f'/api/auth/seat-allocation/runs/{run.id}/unallocated.csv',
                },
            },
            status=status.HTTP_200_OK,
        )


class SeatAllocationRunDetailView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessSeatAllocationsFeature]

    def get(self, request, run_id: int):
        run = get_object_or_404(SeatAllocationRun, id=run_id)
        allocations = run.allocations.select_related('student', 'hall').all()
        return Response(
            {
                'run': SeatAllocationRunSerializer(run).data,
                'allocated': SeatAllocationSerializer(allocations, many=True).data,
                'unallocated_student_ids': run.unallocated_student_ids,
            },
            status=status.HTTP_200_OK,
        )


class SeatAllocationRunAllocatedPdfView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessSeatAllocationsFeature]

    def get(self, request, run_id: int):
        run = get_object_or_404(SeatAllocationRun, id=run_id)
        halls = list(
            ExamHall.objects.filter(id__in=run.selected_hall_ids).select_related('floor', 'floor__block').order_by(
                'floor__block__name', 'floor__name', 'name'
            )
        )
        layouts = {
            l.hall_id: l for l in HallLayout.objects.filter(hall_id__in=[h.id for h in halls])
        }
        alloc_by_hall = defaultdict(list)
        for a in run.allocations.select_related('student').all():
            alloc_by_hall[a.hall_id].append(a)

        page_contents = []
        for hall in halls:
            layout = layouts.get(hall.id)
            if not layout:
                continue
            rows = layout.rows
            cols = layout.columns
            matrix = [[None for _ in range(cols)] for _ in range(rows)]
            for a in alloc_by_hall.get(hall.id, []):
                r = _row_label_to_index(a.seat_row)
                c = a.seat_column - 1
                if 0 <= r < rows and 0 <= c < cols:
                    matrix[r][c] = a.student.student_id
            page_contents.append(
                _build_pdf_page_content(
                    title=f'{hall.floor.block.name} | {hall.floor.name} | {hall.name}',
                    rows=rows,
                    cols=cols,
                    matrix=matrix,
                )
            )

        if not page_contents:
            return Response({'detail': 'No layouts found for selected run.'}, status=status.HTTP_404_NOT_FOUND)

        pdf_bytes = _build_pdf_document(page_contents)
        response = HttpResponse(pdf_bytes, content_type='application/pdf')
        response['Content-Disposition'] = f'attachment; filename="allocated_layout_run_{run.id}.pdf"'
        return response


class SeatAllocationRunUnallocatedCsvView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessSeatAllocationsFeature]

    def get(self, request, run_id: int):
        run = get_object_or_404(SeatAllocationRun, id=run_id)
        ids = run.unallocated_student_ids or []
        students = StudentExamRecord.objects.filter(student_id__in=ids).order_by('student_id')
        workbook = Workbook()
        sheet = workbook.active
        sheet.title = 'Unallocated Students'

        headers = ['Student ID', 'Student Name', 'Subject Code', 'Exam Date', 'Exam Session']
        for idx, header in enumerate(headers, start=1):
            cell = sheet.cell(row=1, column=idx, value=header)
            cell.font = Font(bold=True)
            sheet.column_dimensions[cell.column_letter].width = max(18, len(header) + 2)

        row_index = 2
        for s in students:
            sheet.cell(row=row_index, column=1, value=s.student_id)
            sheet.cell(row=row_index, column=2, value=s.student_name)
            sheet.cell(row=row_index, column=3, value=s.subject_code)
            sheet.cell(row=row_index, column=4, value=str(run.exam_date))
            sheet.cell(row=row_index, column=5, value=run.exam_session)
            row_index += 1

        response = HttpResponse(
            content_type='application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
        )
        response['Content-Disposition'] = f'attachment; filename="unallocated_run_{run.id}.xlsx"'
        workbook.save(response)
        return response


class SeatAllocationFilteredStatusView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessSeatAllocationsFeature]

    def get(self, request):
        exam_date_text = (request.query_params.get('exam_date') or '').strip()
        exam_session = (request.query_params.get('exam_session') or '').strip()
        department = (request.query_params.get('department') or '').strip()
        semester = (request.query_params.get('semester') or '').strip()
        subject = (request.query_params.get('subject') or '').strip()

        exam_date = parse_date(exam_date_text) if exam_date_text else None
        if not exam_date or not exam_session:
            return Response(
                {'detail': 'exam_date and exam_session are required.'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        query = StudentExamRecord.objects.filter(
            exam_date=exam_date,
            exam_session__icontains=exam_session,
        )
        if department and department.lower() != 'none':
            query = query.filter(department__iexact=department)
        if semester and semester.lower() != 'none':
            query = query.filter(semester__icontains=semester)
        if subject and subject.lower() != 'none':
            query = query.filter(Q(subject_name__icontains=subject) | Q(subject_code__icontains=subject))

        candidates = list(query.order_by('student_id'))
        candidate_ids = [s.id for s in candidates]
        latest_run = (
            SeatAllocationRun.objects.filter(
                exam_date=exam_date,
                exam_session__icontains=exam_session,
            )
            .order_by('-created_at')
            .first()
        )
        allocs = list(
            SeatAllocation.objects.filter(
                exam_date=exam_date,
                exam_session__icontains=exam_session,
                student_id__in=candidate_ids,
            ).select_related('student', 'hall', 'hall__floor', 'hall__floor__block')
        )
        alloc_by_student = {a.student_id: a for a in allocs}

        allocated_students = []
        unallocated_students = []
        for s in candidates:
            alloc = alloc_by_student.get(s.id)
            if alloc:
                allocated_students.append(
                    {
                        'student_id': s.student_id,
                        'student_name': s.student_name,
                        'subject_code': s.subject_code,
                        'department': s.department,
                        'semester': s.semester,
                        'block_name': alloc.hall.floor.block.name,
                        'floor_name': alloc.hall.floor.name,
                        'hall_name': alloc.hall.name,
                        'seat_label': alloc.seat_label,
                    }
                )
            else:
                unallocated_students.append(
                    {
                        'student_id': s.student_id,
                        'student_name': s.student_name,
                        'subject_code': s.subject_code,
                        'department': s.department,
                        'semester': s.semester,
                    }
                )

        return Response(
            {
                'allocated_students': allocated_students,
                'unallocated_students': unallocated_students,
                'allocated_count': len(allocated_students),
                'unallocated_count': len(unallocated_students),
                'latest_run_id': latest_run.id if latest_run else 0,
            },
            status=status.HTTP_200_OK,
        )


class SeatAllocationRemoveView(APIView):
    permission_classes = [permissions.IsAuthenticated, CanAccessSeatAllocationsFeature]

    def post(self, request):
        serializer = SeatAllocationRemoveSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        hall = data['hall']
        exam_date = data['exam_date']
        exam_session = data['exam_session']

        qs = SeatAllocation.objects.filter(
            hall=hall,
            exam_date=exam_date,
            exam_session=exam_session,
        )
        allocation_ids = list(qs.values_list('id', flat=True))
        if not allocation_ids:
            return Response(
                {'detail': 'No allocations found for selected hall, date and session.', 'removed_count': 0},
                status=status.HTTP_200_OK,
            )

        with transaction.atomic():
            run_ids = list(
                SeatAllocation.objects.filter(id__in=allocation_ids).values_list('run_id', flat=True).distinct()
            )
            removed_count, _ = SeatAllocation.objects.filter(id__in=allocation_ids).delete()
            for run in SeatAllocationRun.objects.filter(id__in=run_ids):
                run.allocated_count = run.allocations.count()
                run.save(update_fields=['allocated_count'])

        return Response(
            {
                'detail': f'Removed {removed_count} allocations for {hall.floor.block.name} / {hall.floor.name} / {hall.name}.',
                'removed_count': removed_count,
                'hall_id': hall.id,
                'exam_date': str(exam_date),
                'exam_session': exam_session,
            },
            status=status.HTTP_200_OK,
        )


def _session_rank(session_name: str) -> int:
    normalized = (session_name or '').strip().lower()
    if normalized.startswith('afternoon'):
        return 2
    if normalized.startswith('morning'):
        return 1
    return 0


def _auto_clear_expired_invigilator_assignments() -> int:
    """
    Auto-clear invigilator -> hall assignment when slot date is completed.
    If assigned hall has no current/future allocations, assignment is removed.
    """
    today = timezone.localdate()
    active_hall_ids = set(
        SeatAllocation.objects.filter(exam_date__gte=today)
        .values_list('hall_id', flat=True)
        .distinct()
    )
    stale = User.objects.filter(role=User.Roles.INVIGILATOR, assigned_hall__isnull=False)
    if active_hall_ids:
        stale = stale.exclude(assigned_hall_id__in=active_hall_ids)
    return stale.update(assigned_hall=None)


def _resolve_invigilator_scope(request):
    _auto_clear_expired_invigilator_assignments()
    user = request.user
    hall = user.assigned_hall
    if hall is None:
        return None, None, None, None, Response(
            {'detail': 'No hall assigned to this invigilator account.'},
            status=status.HTTP_400_BAD_REQUEST,
        )

    hall = ExamHall.objects.select_related('floor', 'floor__block').filter(id=hall.id).first()
    if hall is None:
        return None, None, None, None, Response(
            {'detail': 'Assigned hall is not available.'},
            status=status.HTTP_404_NOT_FOUND,
        )

    requested_date = parse_date((request.query_params.get('exam_date') or '').strip())
    requested_session = (request.query_params.get('exam_session') or '').strip()

    alloc_qs = SeatAllocation.objects.filter(hall=hall)
    if requested_date:
        alloc_qs = alloc_qs.filter(exam_date=requested_date)
    if requested_session:
        alloc_qs = alloc_qs.filter(exam_session__icontains=requested_session)

    alloc_qs = alloc_qs.select_related('student').order_by('-exam_date', '-created_at')
    allocations = list(alloc_qs)

    if not allocations:
        layout = HallLayout.objects.filter(hall=hall).first()
        return hall, layout, requested_date, requested_session, []

    if requested_date and requested_session:
        slot_date = requested_date
        slot_session = requested_session
    else:
        slot_date = allocations[0].exam_date
        slot_session = allocations[0].exam_session
        for a in allocations[1:]:
            if a.exam_date != slot_date:
                break
            if _session_rank(a.exam_session) > _session_rank(slot_session):
                slot_session = a.exam_session

    slot_allocations = [
        a for a in allocations
        if a.exam_date == slot_date and (a.exam_session or '').strip().lower() == (slot_session or '').strip().lower()
    ]
    layout = HallLayout.objects.filter(hall=hall).first()
    return hall, layout, slot_date, slot_session, slot_allocations


class InvigilatorMyHallView(APIView):
    permission_classes = [permissions.IsAuthenticated, IsInvigilatorRole]

    def get(self, request):
        hall, layout, exam_date, exam_session, scope = _resolve_invigilator_scope(request)
        if isinstance(scope, Response):
            return scope

        allocated_count = len(scope)
        rows = layout.rows if layout else 0
        cols = layout.columns if layout else 0
        capacity = rows * cols
        return Response(
            {
                'hall_id': hall.id,
                'hall_name': hall.name,
                'block_name': hall.floor.block.name,
                'floor_name': hall.floor.name,
                'rows': rows,
                'columns': cols,
                'capacity': capacity,
                'allocated_students': allocated_count,
                'exam_date': str(exam_date) if exam_date else '',
                'exam_session': exam_session or '',
            },
            status=status.HTTP_200_OK,
        )


class InvigilatorHallLayoutView(APIView):
    permission_classes = [permissions.IsAuthenticated, IsInvigilatorRole]

    def get(self, request):
        hall, layout, exam_date, exam_session, scope = _resolve_invigilator_scope(request)
        if isinstance(scope, Response):
            return scope
        if layout is None:
            return Response({'detail': 'No layout configured for assigned hall.'}, status=status.HTTP_404_NOT_FOUND)

        allocation_map = {a.seat_label: a for a in scope}
        seats = []
        for r in range(layout.rows):
            row_label = _row_index_to_label(r)
            for c in range(1, layout.columns + 1):
                seat_label = f'{row_label}{c}'
                allocation = allocation_map.get(seat_label)
                seats.append(
                    {
                        'seat': seat_label,
                        'student_id': allocation.student.student_id if allocation else '',
                        'student': allocation.student.student_name if allocation else '',
                        'subject': allocation.subject_code if allocation else '',
                        'is_allocated': allocation is not None,
                    }
                )

        return Response(
            {
                'hall_id': hall.id,
                'hall_name': hall.name,
                'rows': layout.rows,
                'columns': layout.columns,
                'exam_date': str(exam_date) if exam_date else '',
                'exam_session': exam_session or '',
                'seats': seats,
            },
            status=status.HTTP_200_OK,
        )


class InvigilatorStudentsView(APIView):
    permission_classes = [permissions.IsAuthenticated, IsInvigilatorRole]

    def get(self, request):
        hall, _, exam_date, exam_session, scope = _resolve_invigilator_scope(request)
        if isinstance(scope, Response):
            return scope

        search = (request.query_params.get('search') or '').strip().lower()
        items = []
        for allocation in sorted(scope, key=lambda a: (a.seat_row, a.seat_column)):
            if search:
                s = allocation.student
                searchable = f'{s.student_id} {s.student_name} {allocation.seat_label}'.lower()
                if search not in searchable:
                    continue
            items.append(
                {
                    'seat': allocation.seat_label,
                    'student_id': allocation.student.student_id,
                    'student_name': allocation.student.student_name,
                    'subject': allocation.subject_code,
                }
            )

        try:
            page = max(1, int((request.query_params.get('page') or '1')))
        except ValueError:
            page = 1
        try:
            page_size = min(200, max(1, int((request.query_params.get('page_size') or '50'))))
        except ValueError:
            page_size = 50
        paginator = Paginator(items, page_size)
        try:
            page_obj = paginator.page(page)
        except EmptyPage:
            page_obj = paginator.page(paginator.num_pages if paginator.num_pages > 0 else 1)

        return Response(
            {
                'hall_id': hall.id,
                'hall_name': hall.name,
                'exam_date': str(exam_date) if exam_date else '',
                'exam_session': exam_session or '',
                'count': paginator.count,
                'page': page_obj.number,
                'page_size': page_size,
                'num_pages': paginator.num_pages,
                'results': list(page_obj.object_list),
            },
            status=status.HTTP_200_OK,
        )


class InvigilatorStudentSearchView(APIView):
    permission_classes = [permissions.IsAuthenticated, IsInvigilatorRole]

    def get(self, request):
        _, hall_layout, exam_date, exam_session, scope = _resolve_invigilator_scope(request)
        if isinstance(scope, Response):
            return scope
        query_id = (request.query_params.get('student_id') or '').strip().lower()
        query_name = (request.query_params.get('student_name') or '').strip().lower()
        if not query_id and not query_name:
            return Response(
                {'detail': 'student_id or student_name query parameter is required.'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        found = None
        for allocation in scope:
            sid = allocation.student.student_id.lower()
            sname = allocation.student.student_name.lower()
            if query_id and query_id in sid:
                found = allocation
                break
            if query_name and query_name in sname:
                found = allocation
                break

        if found is None:
            return Response({'detail': 'Student not found in assigned hall.'}, status=status.HTTP_404_NOT_FOUND)

        return Response(
            {
                'student_id': found.student.student_id,
                'student_name': found.student.student_name,
                'subject': found.subject_code,
                'hall': found.hall.name,
                'seat': found.seat_label,
                'exam_date': str(exam_date) if exam_date else '',
                'exam_session': exam_session or '',
                'layout_rows': hall_layout.rows if hall_layout else 0,
                'layout_columns': hall_layout.columns if hall_layout else 0,
            },
            status=status.HTTP_200_OK,
        )


class InvigilatorDownloadSeatingChartView(APIView):
    permission_classes = [permissions.IsAuthenticated, IsInvigilatorRole]

    def get(self, request):
        hall, layout, exam_date, exam_session, scope = _resolve_invigilator_scope(request)
        if isinstance(scope, Response):
            return scope
        if layout is None:
            return Response({'detail': 'No layout configured for assigned hall.'}, status=status.HTTP_404_NOT_FOUND)

        matrix = [[None for _ in range(layout.columns)] for _ in range(layout.rows)]
        for allocation in scope:
            r = _row_label_to_index(allocation.seat_row)
            c = allocation.seat_column - 1
            if 0 <= r < layout.rows and 0 <= c < layout.columns:
                matrix[r][c] = allocation.student.student_id

        title = (
            f'Hall {hall.name} | Block {hall.floor.block.name} | Floor {hall.floor.name} | '
            f'Date {exam_date or "-"} | Session {exam_session or "-"}'
        )
        page_one = _build_pdf_page_content(title=title, rows=layout.rows, cols=layout.columns, matrix=matrix)
        student_lines = []
        for allocation in sorted(scope, key=lambda a: (a.seat_row, a.seat_column)):
            student_lines.append(
                f'{allocation.seat_label}  {allocation.student.student_id}  {allocation.student.student_name}  {allocation.subject_code}'
            )
        page_two = _build_pdf_text_page(
            title=f'Hall {hall.name} - Student List',
            lines=student_lines or ['No allocated students for selected slot.'],
        )

        pdf_bytes = _build_pdf_document([page_one, page_two])
        response = HttpResponse(pdf_bytes, content_type='application/pdf')
        response['Content-Disposition'] = 'attachment; filename="invigilator_seating_chart.pdf"'
        return response


class InvigilatorDownloadStudentListPdfView(APIView):
    permission_classes = [permissions.IsAuthenticated, IsInvigilatorRole]

    def get(self, request):
        hall, _, exam_date, exam_session, scope = _resolve_invigilator_scope(request)
        if isinstance(scope, Response):
            return scope

        lines = []
        for allocation in sorted(scope, key=lambda a: (a.seat_row, a.seat_column)):
            lines.append(
                {
                    'seat': allocation.seat_label,
                    'student_id': allocation.student.student_id,
                    'student_name': allocation.student.student_name,
                    'subject': allocation.subject_code,
                }
            )

        title = (
            f'Student List | Hall {hall.name} | Block {hall.floor.block.name} | Floor {hall.floor.name} | '
            f'Date {exam_date or "-"} | Session {exam_session or "-"}'
        )
        table_page = _build_pdf_table_page(
            title=title,
            headers=['Seat', 'Student ID', 'Student Name', 'Subject'],
            rows=[[r['seat'], r['student_id'], r['student_name'], r['subject']] for r in lines],
        )
        pdf_bytes = _build_pdf_document([table_page])
        response = HttpResponse(pdf_bytes, content_type='application/pdf')
        response['Content-Disposition'] = 'attachment; filename="invigilator_student_list.pdf"'
        return response


class InvigilatorDownloadLayoutPdfView(APIView):
    permission_classes = [permissions.IsAuthenticated, IsInvigilatorRole]

    def get(self, request):
        hall, layout, exam_date, exam_session, scope = _resolve_invigilator_scope(request)
        if isinstance(scope, Response):
            return scope
        if layout is None:
            return Response({'detail': 'No layout configured for assigned hall.'}, status=status.HTTP_404_NOT_FOUND)

        matrix = [[None for _ in range(layout.columns)] for _ in range(layout.rows)]
        for allocation in scope:
            r = _row_label_to_index(allocation.seat_row)
            c = allocation.seat_column - 1
            if 0 <= r < layout.rows and 0 <= c < layout.columns:
                matrix[r][c] = f'{allocation.student.student_id} {allocation.student.student_name}'

        title = (
            f'Seating Layout | Hall {hall.name} | Block {hall.floor.block.name} | Floor {hall.floor.name} | '
            f'Date {exam_date or "-"} | Session {exam_session or "-"}'
        )
        layout_page = _build_pdf_page_content(title=title, rows=layout.rows, cols=layout.columns, matrix=matrix)
        pdf_bytes = _build_pdf_document([layout_page])
        response = HttpResponse(pdf_bytes, content_type='application/pdf')
        response['Content-Disposition'] = 'attachment; filename="invigilator_seating_layout.pdf"'
        return response


class FacultyMailDownloadView(APIView):
    permission_classes = [permissions.AllowAny]

    def get(self, request):
        token = (request.query_params.get('token') or '').strip()
        if not token:
            return Response({'detail': 'token is required.'}, status=status.HTTP_400_BAD_REQUEST)
        try:
            payload = signing.loads(token, salt='faculty-mail-download', max_age=60 * 60 * 24 * 7)
        except SignatureExpired:
            return Response({'detail': 'Download link expired.'}, status=status.HTTP_400_BAD_REQUEST)
        except BadSignature:
            return Response({'detail': 'Invalid download link.'}, status=status.HTTP_400_BAD_REQUEST)

        run_id = int(payload.get('run_id') or 0)
        hall_id = int(payload.get('hall_id') or 0)
        kind = str(payload.get('kind') or '').strip()
        if run_id <= 0 or hall_id <= 0 or kind not in ('students', 'layout'):
            return Response({'detail': 'Invalid download payload.'}, status=status.HTTP_400_BAD_REQUEST)

        run = get_object_or_404(SeatAllocationRun, id=run_id)
        hall = get_object_or_404(ExamHall.objects.select_related('floor', 'floor__block'), id=hall_id)
        if hall.id not in (run.selected_hall_ids or []):
            return Response({'detail': 'Hall not part of the referenced allocation run.'}, status=status.HTTP_400_BAD_REQUEST)

        scope = list(
            run.allocations.filter(hall=hall).select_related('student').order_by('seat_row', 'seat_column')
        )
        if kind == 'students':
            workbook = Workbook()
            sheet = workbook.active
            sheet.title = 'Students'
            headers = ['Seat', 'Student ID', 'Student Name', 'Subject']
            for idx, header in enumerate(headers, start=1):
                cell = sheet.cell(row=1, column=idx, value=header)
                cell.font = Font(bold=True)
                sheet.column_dimensions[cell.column_letter].width = max(16, len(header) + 4)
            row_idx = 2
            for allocation in scope:
                sheet.cell(row=row_idx, column=1, value=allocation.seat_label)
                sheet.cell(row=row_idx, column=2, value=allocation.student.student_id)
                sheet.cell(row=row_idx, column=3, value=allocation.student.student_name)
                sheet.cell(row=row_idx, column=4, value=allocation.subject_code)
                row_idx += 1
            response = HttpResponse(
                content_type='application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
            )
            response['Content-Disposition'] = (
                f'attachment; filename="faculty_students_run_{run.id}_{hall.name}.xlsx"'
            )
            workbook.save(response)
            return response

        layout = HallLayout.objects.filter(hall=hall).first()
        if layout is None:
            return Response({'detail': 'No hall layout configured.'}, status=status.HTTP_404_NOT_FOUND)

        matrix = [[None for _ in range(layout.columns)] for _ in range(layout.rows)]
        for allocation in scope:
            r = _row_label_to_index(allocation.seat_row)
            c = allocation.seat_column - 1
            if 0 <= r < layout.rows and 0 <= c < layout.columns:
                matrix[r][c] = f'{allocation.student.student_id} {allocation.student.student_name}'
        title = (
            f'Seating Layout | Hall {hall.name} | Block {hall.floor.block.name} | Floor {hall.floor.name} | '
            f'Date {run.exam_date} | Session {run.exam_session}'
        )
        page = _build_pdf_page_content(title=title, rows=layout.rows, cols=layout.columns, matrix=matrix)
        pdf_bytes = _build_pdf_document([page])
        response = HttpResponse(pdf_bytes, content_type='application/pdf')
        response['Content-Disposition'] = f'attachment; filename="faculty_layout_run_{run.id}_{hall.name}.pdf"'
        return response


class _SeatAllocationEngineResult:
    def __init__(self):
        self.total_candidates = 0
        self.total_capacity = 0
        self.free_seats = 0
        self.allocated_count = 0
        self.unallocated_count = 0
        self.remaining_seats = 0
        self.allocations = []
        self.unallocated_students = []
        self.constraint_violations = []
        self.selected_hall_ids = []

    def preview_payload(self):
        return {
            'total_students': self.total_candidates,
            'seat_capacity': self.total_capacity,
            'free_seats': self.free_seats,
            'allocatable': self.allocated_count,
            'not_allocatable': self.unallocated_count,
            'remaining_seats': self.remaining_seats,
            'sufficient': self.unallocated_count == 0,
            'requires_proceed': self.unallocated_count > 0,
            'constraint_violations_count': len(self.constraint_violations),
        }


class _SeatAllocationEngineContext:
    def __init__(self, data):
        self.data = data

    def compute(self):
        result = _SeatAllocationEngineResult()
        selected_halls = self._resolve_halls()
        result.selected_hall_ids = [h.id for h in selected_halls]
        if not selected_halls:
            return result

        layouts = {
            l.hall_id: l
            for l in HallLayout.objects.filter(hall_id__in=result.selected_hall_ids)
        }
        halls = [h for h in selected_halls if h.id in layouts]
        if not halls:
            return result
        hall_ids = [h.id for h in halls]

        existing_hall_allocations = list(
            SeatAllocation.objects.filter(
                exam_date=self.data['exam_date'],
                exam_session=self.data['exam_session'],
                hall_id__in=hall_ids,
            )
            .select_related('student')
            .order_by('hall_id', 'seat_row', 'seat_column')
        )
        allocated_student_ids = set(
            SeatAllocation.objects.filter(
                exam_date=self.data['exam_date'],
                exam_session=self.data['exam_session'],
            ).values_list('student_id', flat=True)
        )

        candidates = self._load_candidates(exclude_student_ids=allocated_student_ids)
        result.total_candidates = len(candidates)

        hall_state = {}
        total_capacity = 0
        used_seats = 0
        for hall in halls:
            layout = layouts[hall.id]
            rows = layout.rows
            cols = layout.columns
            total_capacity += rows * cols
            matrix_subject = [[None for _ in range(cols)] for _ in range(rows)]
            matrix_student = [[None for _ in range(cols)] for _ in range(rows)]
            for a in existing_hall_allocations:
                if a.hall_id != hall.id:
                    continue
                r = _row_label_to_index(a.seat_row)
                c = a.seat_column - 1
                if 0 <= r < rows and 0 <= c < cols:
                    matrix_subject[r][c] = a.subject_code
                    matrix_student[r][c] = a.student.student_id
                    used_seats += 1
            hall_state[hall.id] = {
                'hall': hall,
                'rows': rows,
                'cols': cols,
                'subj': matrix_subject,
                'stud': matrix_student,
            }
        result.total_capacity = total_capacity
        result.free_seats = max(0, total_capacity - used_seats)

        ordered_students = self._order_students(candidates)
        for student in ordered_students:
            placed = self._try_place(student, hall_state, allow_violation=False)
            if placed is None:
                placed = self._try_place(student, hall_state, allow_violation=True)
            if placed is None:
                result.unallocated_students.append(student)
                continue

            allocation = {
                'student': student,
                'hall': placed['hall'],
                'seat_row': _row_index_to_label(placed['row']),
                'seat_column': placed['col'] + 1,
                'seat_label': f'{_row_index_to_label(placed["row"])}{placed["col"] + 1}',
                'subject_code': student.subject_code or student.subject_name,
                'constraint_violation': placed['violation'],
            }
            if placed['violation']:
                result.constraint_violations.append(
                    {
                        'student_id': student.student_id,
                        'subject_code': allocation['subject_code'],
                        'hall': placed['hall'].name,
                        'seat_label': allocation['seat_label'],
                        'reason': 'Horizontal adjacency rule relaxed due to constraints.',
                    }
                )
            result.allocations.append(allocation)

        result.allocated_count = len(result.allocations)
        result.unallocated_count = len(result.unallocated_students)
        result.remaining_seats = max(0, result.free_seats - result.allocated_count)
        return result

    def _resolve_halls(self):
        hall_ids = self.data.get('hall_ids', [])
        floor_ids = self.data.get('floor_ids', [])
        block_ids = self.data.get('block_ids', [])

        halls = ExamHall.objects.select_related('floor', 'floor__block')
        if hall_ids:
            halls = halls.filter(id__in=hall_ids)
        elif floor_ids:
            halls = halls.filter(floor_id__in=floor_ids)
        elif block_ids:
            halls = halls.filter(floor__block_id__in=block_ids)
        return list(halls.order_by('floor__block__name', 'floor__name', 'name'))

    def _load_candidates(self, exclude_student_ids):
        query = StudentExamRecord.objects.filter(
            exam_date=self.data['exam_date'],
            exam_session__icontains=self.data['exam_session'],
        )
        departments = self.data.get('departments', [])
        semesters = self.data.get('semesters', [])
        subjects = self.data.get('subjects', [])

        if departments:
            dep_q = Q()
            for dep in departments:
                dep_q |= Q(department__iexact=dep)
            query = query.filter(dep_q)
        if semesters:
            sem_q = Q()
            for sem in semesters:
                sem_q |= Q(semester__icontains=sem)
            query = query.filter(sem_q)
        if subjects:
            sq = Q()
            for s in subjects:
                sq |= Q(subject_name__icontains=s) | Q(subject_code__icontains=s)
            query = query.filter(sq)
        if exclude_student_ids:
            query = query.exclude(id__in=exclude_student_ids)
        return list(query.order_by('student_id'))

    def _order_students(self, students):
        groups = defaultdict(list)
        for s in students:
            key = (s.subject_code or s.subject_name or '').strip().upper()
            groups[key].append(s)

        slots = []
        for subject in sorted(groups.keys()):
            members = groups[subject]
            seed = f'{self.data["exam_date"]}|{self.data["exam_session"]}|{subject}'
            rng = random.Random(seed)
            rng.shuffle(members)
            slots.append(members)

        ordered = []
        while True:
            progressed = False
            for bucket in slots:
                if bucket:
                    ordered.append(bucket.pop(0))
                    progressed = True
            if not progressed:
                break
        return ordered

    def _try_place(self, student, hall_state, allow_violation):
        subject = (student.subject_code or student.subject_name or '').strip().upper()
        for state in hall_state.values():
            rows = state['rows']
            cols = state['cols']
            matrix_subj = state['subj']
            matrix_stud = state['stud']
            for r in range(rows):
                for c in range(cols):
                    if matrix_stud[r][c] is not None:
                        continue
                    left = matrix_subj[r][c - 1] if c - 1 >= 0 else None
                    right = matrix_subj[r][c + 1] if c + 1 < cols else None
                    violates = left == subject or right == subject
                    if violates and not allow_violation:
                        continue
                    matrix_subj[r][c] = subject
                    matrix_stud[r][c] = student.student_id
                    return {
                        'hall': state['hall'],
                        'row': r,
                        'col': c,
                        'violation': violates,
                    }
        return None


def _row_index_to_label(idx: int) -> str:
    label = ''
    n = idx + 1
    while n > 0:
        n, rem = divmod(n - 1, 26)
        label = chr(65 + rem) + label
    return label


def _row_label_to_index(label: str) -> int:
    label = (label or '').strip().upper()
    total = 0
    for ch in label:
        if 'A' <= ch <= 'Z':
            total = total * 26 + (ord(ch) - 64)
    return max(0, total - 1)


def _pdf_escape(text: str) -> str:
    return text.replace('\\', '\\\\').replace('(', '\\(').replace(')', '\\)')


def _build_pdf_page_content(title: str, rows: int, cols: int, matrix):
    page_w = 595
    page_h = 842
    margin_x = 28
    top_y = page_h - 44
    usable_w = page_w - (2 * margin_x)
    seat_w = max(26, min(86, usable_w / max(1, cols)))
    seat_h = max(24, min(56, (page_h - 190) / max(1, rows)))
    grid_w = seat_w * cols
    start_x = margin_x + (usable_w - grid_w) / 2
    title_parts = [part.strip() for part in str(title).split('|') if part.strip()]
    title_lines = []
    current = ''
    for part in title_parts:
        candidate = f'{current} | {part}' if current else part
        if len(candidate) <= 78:
            current = candidate
        else:
            if current:
                title_lines.append(current)
            current = part
    if current:
        title_lines.append(current)
    if not title_lines:
        title_lines = [title[:78]]

    start_y = top_y - 18 - (len(title_lines) * 16)

    lines = []
    for i, t_line in enumerate(title_lines):
        y = top_y - (i * 16)
        font_size = 14 if i == 0 else 10
        lines.append('BT /F1 %d Tf 36 %.2f Td (%s) Tj ET' % (font_size, y, _pdf_escape(t_line[:95])))
    for r in range(rows):
        for c in range(cols):
            x = start_x + (c * seat_w)
            y = start_y - ((r + 1) * seat_h)
            student_id = matrix[r][c]
            if student_id:
                lines.append('0.22 0.62 0.95 rg')
            else:
                lines.append('0.92 0.94 0.97 rg')
            lines.append(f'{x:.2f} {y:.2f} {seat_w - 2:.2f} {seat_h - 2:.2f} re f')
            lines.append('0.35 0.40 0.46 RG')
            lines.append(f'{x:.2f} {y:.2f} {seat_w - 2:.2f} {seat_h - 2:.2f} re S')
            label = student_id if student_id else f'{_row_index_to_label(r)}{c + 1}'
            label_text = str(label).strip()
            if student_id and ' ' in label_text:
                seat_id = label_text.split(' ', 1)[0]
                seat_name = label_text.split(' ', 1)[1]
                text_a = seat_id[:22]
                text_b = seat_name[:22]
            else:
                text_a = label_text[:22]
                text_b = ''

            lines.append('0 0 0 rg')
            font_main = 8 if seat_h >= 30 else 7
            lines.append('BT /F1 %d Tf %.2f %.2f Td (%s) Tj ET' % (font_main, x + 3, y + seat_h - 11, _pdf_escape(text_a)))
            if text_b:
                lines.append('BT /F1 7 Tf %.2f %.2f Td (%s) Tj ET' % (x + 3, y + 5, _pdf_escape(text_b)))
    return '\n'.join(lines).encode('latin-1', errors='ignore')


def _build_pdf_text_page(title: str, lines):
    chunks = ['BT /F1 16 Tf 40 805 Td (%s) Tj ET' % _pdf_escape(title)]
    y = 780
    for line in lines[:120]:
        chunks.append('BT /F1 10 Tf 40 %d Td (%s) Tj ET' % (y, _pdf_escape(str(line)[:100])))
        y -= 14
        if y < 40:
            break
    return '\n'.join(chunks).encode('latin-1', errors='ignore')


def _build_pdf_table_page(title: str, headers, rows):
    page_w = 595
    margin_x = 34
    top_y = 805
    table_y_start = 752
    row_h = 20
    max_rows = 30
    visible_rows = rows[:max_rows]

    col_count = max(1, len(headers))
    table_w = page_w - (2 * margin_x)
    col_w = table_w / col_count

    title_parts = [part.strip() for part in str(title).split('|') if part.strip()]
    title_lines = []
    current = ''
    for part in title_parts:
        candidate = f'{current} | {part}' if current else part
        if len(candidate) <= 78:
            current = candidate
        else:
            if current:
                title_lines.append(current)
            current = part
    if current:
        title_lines.append(current)
    if not title_lines:
        title_lines = [str(title)[:78]]

    chunks = []
    for i, t_line in enumerate(title_lines):
        y = top_y - (i * 14)
        fs = 13 if i == 0 else 10
        chunks.append('BT /F1 %d Tf 40 %d Td (%s) Tj ET' % (fs, y, _pdf_escape(t_line[:95])))
    table_y_start = top_y - (len(title_lines) * 14) - 12

    total_rows_drawn = len(visible_rows) + 1  # header + data
    table_h = row_h * total_rows_drawn
    table_y_bottom = table_y_start - table_h

    # Header background
    chunks.append('0.92 0.95 0.99 rg')
    chunks.append(f'{margin_x:.2f} {table_y_start - row_h:.2f} {table_w:.2f} {row_h:.2f} re f')

    # Outer border
    chunks.append('0.30 0.36 0.44 RG')
    chunks.append('0.8 w')
    chunks.append(f'{margin_x:.2f} {table_y_bottom:.2f} {table_w:.2f} {table_h:.2f} re S')

    # Vertical lines
    for i in range(1, col_count):
        x = margin_x + (i * col_w)
        chunks.append(f'{x:.2f} {table_y_bottom:.2f} m {x:.2f} {table_y_start:.2f} l S')

    # Horizontal lines
    for i in range(1, total_rows_drawn):
        y = table_y_start - (i * row_h)
        chunks.append(f'{margin_x:.2f} {y:.2f} m {margin_x + table_w:.2f} {y:.2f} l S')

    # Header text
    for idx, header in enumerate(headers):
        tx = margin_x + (idx * col_w) + 4
        ty = table_y_start - 14
        chunks.append('0 0 0 rg')
        chunks.append('BT /F1 9 Tf %.2f %.2f Td (%s) Tj ET' % (tx, ty, _pdf_escape(str(header)[:26])))

    # Row text
    for r_idx, row in enumerate(visible_rows):
        base_y = table_y_start - row_h - (r_idx * row_h) - 14
        for c_idx in range(col_count):
            value = row[c_idx] if c_idx < len(row) else ''
            tx = margin_x + (c_idx * col_w) + 4
            chunks.append('0 0 0 rg')
            chunks.append('BT /F1 8 Tf %.2f %.2f Td (%s) Tj ET' % (tx, base_y, _pdf_escape(str(value)[:26])))

    if len(rows) > max_rows:
        chunks.append('BT /F1 8 Tf 40 80 Td (%s) Tj ET' % _pdf_escape(f'Note: showing first {max_rows} rows of {len(rows)}.'))

    return '\n'.join(chunks).encode('latin-1', errors='ignore')


def _build_pdf_document(page_streams):
    objects = {}
    catalog_id = 1
    pages_id = 2
    font_id = 3
    next_id = 4
    page_ids = []
    content_ids = []

    for stream in page_streams:
        page_id = next_id
        content_id = next_id + 1
        next_id += 2
        page_ids.append(page_id)
        content_ids.append(content_id)
        objects[content_id] = b'<< /Length %d >>\nstream\n%s\nendstream' % (len(stream), stream)

    objects[font_id] = b'<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>'
    kids = ' '.join([f'{pid} 0 R' for pid in page_ids])
    objects[pages_id] = f'<< /Type /Pages /Count {len(page_ids)} /Kids [{kids}] >>'.encode('latin-1')

    for page_id, content_id in zip(page_ids, content_ids):
        objects[page_id] = (
            f'<< /Type /Page /Parent {pages_id} 0 R '
            f'/MediaBox [0 0 595 842] '
            f'/Resources << /Font << /F1 {font_id} 0 R >> >> '
            f'/Contents {content_id} 0 R >>'
        ).encode('latin-1')

    objects[catalog_id] = f'<< /Type /Catalog /Pages {pages_id} 0 R >>'.encode('latin-1')

    total = max(objects.keys())
    out = bytearray()
    out.extend(b'%PDF-1.4\n')
    offsets = [0] * (total + 1)

    for i in range(1, total + 1):
        offsets[i] = len(out)
        out.extend(f'{i} 0 obj\n'.encode('latin-1'))
        out.extend(objects[i])
        out.extend(b'\nendobj\n')

    xref_start = len(out)
    out.extend(f'xref\n0 {total + 1}\n'.encode('latin-1'))
    out.extend(b'0000000000 65535 f \n')
    for i in range(1, total + 1):
        out.extend(f'{offsets[i]:010d} 00000 n \n'.encode('latin-1'))
    out.extend(f'trailer << /Size {total + 1} /Root {catalog_id} 0 R >>\n'.encode('latin-1'))
    out.extend(f'startxref\n{xref_start}\n%%EOF'.encode('latin-1'))
    return bytes(out)
